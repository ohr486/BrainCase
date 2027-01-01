defmodule BrainCase.Factory.ActivityTest do
  use ExUnit.Case, async: true

  alias BrainCase.Factory.Activity
  alias BrainCase.Factory.Activity.GitHub.Account
  alias BrainCase.Factory.Activity.GitHub.Comment
  alias BrainCase.Factory.Activity.GitHub.Issue
  alias BrainCase.Factory.Activity.GitHub.IssueEvent
  alias BrainCase.Factory.Activity.GitHub.PullRequest
  alias BrainCase.Factory.Activity.GitHub.Review
  alias BrainCase.Factory.Activity.GitHub.ReviewComment
  alias BrainCase.Factory.Activity.Snapshot

  @human %Account{login: "someone", type: "User"}
  @factory %Account{login: "braincase-factory[bot]", type: "Bot"}
  @workflow %Account{login: "github-actions[bot]", type: "Bot"}

  @from ~U[2027-01-01 00:00:00Z]
  @to ~U[2027-01-02 00:00:00Z]

  defp at(time), do: DateTime.new!(~D[2027-01-01], time, "Etc/UTC")

  defp issue(number, opts \\ []) do
    %Issue{
      number: number,
      pull_request?: Keyword.get(opts, :pull_request?, false),
      author: Keyword.get(opts, :author, @human),
      labels: Keyword.get(opts, :labels, []),
      created_at: Keyword.get(opts, :created_at, ~U[2026-12-01 00:00:00Z])
    }
  end

  defp pull_request(number, head_ref, issue_line \\ nil) do
    %PullRequest{
      number: number,
      head_ref: head_ref,
      issue_line: issue_line,
      updated_at: ~U[2027-01-01 00:00:00Z]
    }
  end

  defp issue_event(id, event, number, opts \\ []) do
    %IssueEvent{
      id: id,
      event: event,
      account: Keyword.get(opts, :account, @human),
      number: number,
      pull_request?: Keyword.get(opts, :pull_request?, false),
      label: Keyword.get(opts, :label),
      at: Keyword.get(opts, :at, at(~T[01:00:00]))
    }
  end

  defp snapshot(fields) do
    struct!(
      Snapshot,
      Keyword.merge(
        [
          issues: [],
          pull_requests: [],
          issue_events: [],
          comments: [],
          review_comments: [],
          reviews: []
        ],
        fields
      )
    )
  end

  defp rows(fields), do: fields |> snapshot() |> Activity.rows(@from, @to)

  defp events(fields) do
    {records, _skipped} = rows(fields)
    Enum.map(records, &{&1["event_id"], &1})
  end

  describe "role/1" do
    test "工場の App、ワークフロー、ほかのボット、人、分からないアカウントを見分ける" do
      assert Activity.role(@factory) == "factory"
      assert Activity.role(@workflow) == "workflow"
      assert Activity.role(%Account{login: "dependabot[bot]", type: "Bot"}) == "bot"
      assert Activity.role(@human) == "human"
      assert Activity.role(%Account{login: "someone", type: nil}) == "human"
      # 消えたアカウント (GitHub が ghost という人のアカウントで返す)
      assert Activity.role(%Account{login: "ghost", type: "User"}) == "human"
      assert Activity.role(nil) == nil
    end
  end

  test "期間の中に作った Issue と PR を、項目を正本の形で書き、アカウント名を書かない" do
    opened_issue =
      issue(12, created_at: at(~T[00:00:00]), labels: ["worker:local-agent", "type:task"])

    pr =
      issue(34, pull_request?: true, author: @factory, created_at: at(~T[23:59:59]))

    before = issue(5, created_at: ~U[2026-12-31 23:59:59Z])
    after_to = issue(6, created_at: @to)

    {records, []} =
      rows(
        issues: [opened_issue, pr, before, after_to],
        pull_requests: [pull_request(34, "claude/issue-12-fix")]
      )

    assert records == [
             %{
               "schema" => 1,
               "event_id" => "issue_opened:12",
               "event" => "issue_opened",
               "kind" => "issue",
               "number" => 12,
               "actor_role" => "human",
               "work_issue" => 12,
               "worker" => "local-agent",
               "label" => nil,
               "review_state" => nil,
               "occurred_at" => "2027-01-01T00:00:00Z"
             },
             %{
               "schema" => 1,
               "event_id" => "pr_opened:34",
               "event" => "pr_opened",
               "kind" => "pull_request",
               "number" => 34,
               "actor_role" => "factory",
               "work_issue" => 12,
               "worker" => "local-agent",
               "label" => nil,
               "review_state" => nil,
               "occurred_at" => "2027-01-01T23:59:59Z"
             }
           ]

    refute records |> JSON.encode!() |> String.contains?("someone")
  end

  test "マージした PR の最後の closed は、時刻がずれていても pr_merged と組にして書かない" do
    events = [
      # 一度マージせずに閉じ、開き直してからマージした PR
      issue_event(1, "closed", 34, pull_request?: true, at: at(~T[01:00:00])),
      issue_event(2, "reopened", 34, pull_request?: true, at: at(~T[02:00:00])),
      issue_event(3, "merged", 34, pull_request?: true, at: at(~T[03:00:00])),
      issue_event(4, "closed", 34, pull_request?: true, at: at(~T[03:00:01])),
      # マージせずに閉じた PR
      issue_event(5, "closed", 35, pull_request?: true, account: @workflow),
      # Issue
      issue_event(6, "closed", 12),
      issue_event(7, "reopened", 12),
      # 書かない出来事
      issue_event(8, "referenced", 12),
      issue_event(9, "merged", 12)
    ]

    found = events(issue_events: events) |> Map.new()

    assert Map.keys(found) |> Enum.sort() ==
             Enum.sort(~w(pr_closed:1 pr_reopened:2 pr_merged:3 pr_closed:5
                          issue_closed:6 issue_reopened:7))

    assert found["pr_closed:5"]["actor_role"] == "workflow"
    assert found["issue_closed:6"]["kind"] == "issue"
  end

  test "マージと組の closed は、期間の外のマージの出来事でも見分ける" do
    events = [
      issue_event(3, "merged", 34, pull_request?: true, at: ~U[2026-12-31 23:59:59Z]),
      issue_event(4, "closed", 34, pull_request?: true, at: at(~T[00:00:00]))
    ]

    assert events(issue_events: events) == []
  end

  test "ラベルは、工場と Issue の仕組みのラベルだけ名前を書き、ほかは other にする" do
    events = [
      issue_event(1, "labeled", 12, label: "factory:ready"),
      issue_event(2, "unlabeled", 12, label: "needs:template", account: @workflow),
      issue_event(3, "labeled", 12, label: "good first issue"),
      issue_event(4, "labeled", 12, label: "type:bug"),
      issue_event(5, "labeled", 12, label: "worker:human")
    ]

    found = events(issue_events: events) |> Map.new()

    assert found["label_added:1"]["label"] == "factory:ready"
    assert found["label_removed:2"]["label"] == "needs:template"
    assert found["label_removed:2"]["actor_role"] == "workflow"
    assert found["label_added:3"]["label"] == "other"
    assert found["label_added:4"]["label"] == "type:bug"
    assert found["label_added:5"]["label"] == "worker:human"
  end

  test "工場の App の印のあるコメントだけを工場のレビューにし、Issue と PR は一覧で見分ける" do
    comment = fn id, author, number, marker? ->
      %Comment{
        id: id,
        author: author,
        number: number,
        factory_review_marker?: marker?,
        at: at(~T[01:00:00])
      }
    end

    comments = [
      comment.(1, @factory, 34, true),
      comment.(2, @factory, 34, false),
      # 人が印を書いても、工場のレビューにしない
      comment.(3, @human, 34, true),
      comment.(4, @human, 12, false),
      comment.(5, nil, 12, false)
    ]

    found =
      events(issues: [issue(12), issue(34, pull_request?: true)], comments: comments) |> Map.new()

    assert found["factory_review_created:1"]["kind"] == "pull_request"
    assert found["comment_created:2"]["actor_role"] == "factory"
    assert found["comment_created:3"]["actor_role"] == "human"
    assert found["comment_created:4"]["kind"] == "issue"
    assert found["comment_created:5"]["actor_role"] == nil
  end

  test "一覧にない Issue か PR へのコメントは、理由を添えて書かない" do
    comment = %Comment{
      id: 1,
      author: @human,
      number: 99,
      factory_review_marker?: false,
      at: at(~T[01:00:00])
    }

    assert {[], [%{"reason" => reason}]} = rows(comments: [comment])
    assert reason =~ "#99"

    outside = %{comment | at: @to}
    assert rows(comments: [outside]) == {[], []}
  end

  test "行へのコメントとレビューを書き、下書きのレビューは書かない。知らない状態は理由を添えて書かない" do
    review = fn id, state, submitted_at ->
      %Review{id: id, author: @human, number: 34, state: state, submitted_at: submitted_at}
    end

    reviews = [
      review.(1, "APPROVED", at(~T[01:00:00])),
      review.(2, "CHANGES_REQUESTED", at(~T[01:00:00])),
      review.(3, "COMMENTED", at(~T[01:00:00])),
      review.(4, "DISMISSED", at(~T[01:00:00])),
      review.(5, "PENDING", nil),
      review.(6, "COMMENTED", nil),
      review.(7, "SOMETHING", at(~T[01:00:00]))
    ]

    review_comments = [
      %ReviewComment{id: 8, author: @human, number: 34, at: at(~T[01:00:00])}
    ]

    {records, skipped} = rows(reviews: reviews, review_comments: review_comments)
    found = Map.new(records, &{&1["event_id"], &1})

    assert found["review_submitted:1"]["review_state"] == "approved"
    assert found["review_submitted:2"]["review_state"] == "changes_requested"
    assert found["review_submitted:3"]["review_state"] == "commented"
    assert found["review_submitted:4"]["review_state"] == "dismissed"
    assert found["review_comment_created:8"]["kind"] == "pull_request"
    assert map_size(found) == 5
    assert [%{"reason" => reason}] = skipped
    assert reason =~ "SOMETHING"
  end

  test "PR の作業の Issue は、工場のブランチ、本文の行、ほかのブランチの名前の順に読む" do
    issues = [
      issue(1, labels: ["worker:factory"]),
      issue(2, labels: ["worker:local-agent"]),
      issue(3, labels: ["worker:human"]),
      # 作業者のラベルが2つあれば、作業者は分からない
      issue(4, labels: ["worker:human", "worker:factory"])
    ]

    pull_requests = [
      pull_request(10, "claude/issue-1-x", 2),
      pull_request(11, "docs/3-x", 2),
      pull_request(12, "docs/3-x"),
      pull_request(13, "docs/4-x"),
      pull_request(14, "some-branch"),
      pull_request(15, "docs/0-x"),
      pull_request(16, "docs/99-x"),
      # 種類でない名前の数字は、作業の Issue と読まない
      pull_request(18, "release/2027-01-02"),
      pull_request(19, "dependabot/github_actions/x-1")
    ]

    review_comments =
      for number <- 10..19 do
        %ReviewComment{id: number, author: @human, number: number, at: at(~T[01:00:00])}
      end

    found =
      events(issues: issues, pull_requests: pull_requests, review_comments: review_comments)
      |> Map.new(fn {_id, row} -> {row["number"], {row["work_issue"], row["worker"]}} end)

    assert found == %{
             10 => {1, "factory"},
             11 => {2, "local-agent"},
             12 => {3, "human"},
             13 => {4, nil},
             14 => {nil, nil},
             15 => {nil, nil},
             16 => {99, nil},
             # PR の一覧にない PR
             17 => {nil, nil},
             18 => {nil, nil},
             19 => {nil, nil}
           }
  end

  test "行は、起きた時刻と event_id の順に並べる" do
    events = [
      issue_event(2, "closed", 12, at: at(~T[02:00:00])),
      issue_event(1, "reopened", 12, at: at(~T[02:00:00])),
      issue_event(3, "closed", 13, at: at(~T[01:00:00]))
    ]

    assert events(issue_events: events) |> Enum.map(&elem(&1, 0)) ==
             ~w(issue_closed:3 issue_closed:2 issue_reopened:1)
  end
end
