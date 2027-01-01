defmodule BrainCase.Factory.Record.PullRequestTest do
  use ExUnit.Case, async: true

  alias BrainCase.Factory.Record.GitHub
  alias BrainCase.Factory.Record.PullRequest

  @factory "braincase-factory[bot]"
  @opened ~U[2027-01-01 01:00:00Z]
  @closed ~U[2027-01-02 00:00:00Z]

  defp pull(overrides \\ []) do
    struct!(
      %GitHub.PullRequest{
        number: 34,
        author: @factory,
        head_ref: "claude/issue-12-20270101-0100",
        merged: true,
        created_at: @opened,
        closed_at: @closed
      },
      overrides
    )
  end

  defp activity(overrides \\ %{}) do
    Map.merge(
      %{
        label_events: [],
        comments: [],
        commits: [commit(@factory)],
        required_checks: [required("gitleaks", 15_368)],
        check_runs: [check("gitleaks", "success", ~U[2027-01-01 01:10:00Z])]
      },
      overrides
    )
  end

  defp check(name, conclusion, completed_at, app_id \\ 15_368),
    do: %GitHub.CheckRun{
      name: name,
      app_id: app_id,
      conclusion: conclusion,
      completed_at: completed_at
    }

  defp required(context, integration_id),
    do: %GitHub.RequiredCheck{context: context, integration_id: integration_id}

  defp commit(author), do: %GitHub.Commit{author: author}

  defp label(label, at), do: %GitHub.LabelEvent{label: label, at: at}

  defp comment(body, overrides \\ []),
    do:
      struct!(
        %GitHub.Comment{
          body: body,
          user_type: "User",
          association: "OWNER",
          at: ~U[2027-01-01 02:00:00Z]
        },
        overrides
      )

  test "閉じた工場の PR から、PR の記録の行を作る" do
    assert PullRequest.build(pull(), activity()) ==
             {:ok,
              %{
                "schema" => 1,
                "issue_number" => 12,
                "pr_number" => 34,
                "merged" => true,
                "fix_requests" => 0,
                "human_pushes" => 0,
                "ready_at" => nil,
                "opened_at" => "2027-01-01T01:00:00Z",
                "checks_passed_at" => "2027-01-01T01:10:00Z",
                "closed_at" => "2027-01-02T00:00:00Z"
              }}
  end

  test "工場の PR ではない、閉じていない、ブランチから Issue が分からない PR は、記録しない" do
    assert {:skipped, "工場の PR ではない"} = PullRequest.build(pull(author: "ohr486"), activity())
    assert {:skipped, "PR が閉じていない"} = PullRequest.build(pull(closed_at: nil), activity())
    assert {:skipped, message} = PullRequest.build(pull(head_ref: "feat/12-x"), activity())
    assert message =~ "feat/12-x"
  end

  test "修正の頼みは、修正のワークフローの起動の条件と同じコメントを、閉じるまでの分だけ数える" do
    comments = [
      comment("@braincase-factory テストを直して"),
      comment("@BrainCase-Factory 本文も直して", association: "COLLABORATOR"),
      comment("ありがとう @braincase-factory"),
      comment("@braincase-factory bot から", user_type: "Bot"),
      comment("@braincase-factory 外の人から", association: "CONTRIBUTOR"),
      comment("@braincase-factory 閉じた後", at: ~U[2027-01-02 00:00:01Z])
    ]

    {:ok, record} = PullRequest.build(pull(), activity(%{comments: comments}))
    assert record["fix_requests"] == 2
  end

  test "人の push は、作り手が工場の App ではないコミットを数える (アカウントにつながらないコミットも人とする)" do
    {:ok, record} =
      PullRequest.build(
        pull(),
        activity(%{commits: Enum.map([@factory, "ohr486", nil, @factory], &commit/1)})
      )

    assert record["human_pushes"] == 2
  end

  test "factory:ready は、PR を作る前で最も新しいものの時刻にする" do
    events = [
      label("factory:ready", ~U[2027-01-01 00:00:00Z]),
      label("factory:ready", ~U[2027-01-01 00:30:00Z]),
      label("type:task", ~U[2027-01-01 00:40:00Z]),
      label("factory:ready", ~U[2027-01-01 01:00:01Z])
    ]

    {:ok, record} = PullRequest.build(pull(), activity(%{label_events: events}))
    assert record["ready_at"] == "2027-01-01T00:30:00Z"
  end

  test "必須のチェックがすべて通ったら、通ったうち最も遅い時刻にする (飛ばしたものも通ったとする)" do
    required = [
      required("gitleaks", 15_368),
      required("elixir / test", nil)
    ]

    runs = [
      check("gitleaks", "failure", ~U[2027-01-01 01:05:00Z]),
      check("gitleaks", "success", ~U[2027-01-01 01:10:00Z]),
      check("gitleaks", "success", ~U[2027-01-01 01:30:00Z], 999),
      check("elixir / test", "skipped", ~U[2027-01-01 01:20:00Z], 1)
    ]

    {:ok, record} =
      PullRequest.build(pull(), activity(%{required_checks: required, check_runs: runs}))

    assert record["checks_passed_at"] == "2027-01-01T01:20:00Z"
  end

  test "必須のチェックが1つでも通っていないか、必須のチェックがなければ null にする" do
    cases = [
      [
        check("gitleaks", "success", ~U[2027-01-01 01:10:00Z]),
        check("gitleaks", "failure", ~U[2027-01-01 01:20:00Z])
      ],
      [check("gitleaks", nil, nil)],
      [check("gitleaks", "success", ~U[2027-01-01 01:10:00Z], 999)],
      []
    ]

    for runs <- cases do
      {:ok, record} = PullRequest.build(pull(), activity(%{check_runs: runs}))
      assert record["checks_passed_at"] == nil
    end

    {:ok, record} = PullRequest.build(pull(), activity(%{required_checks: []}))
    assert record["checks_passed_at"] == nil
  end

  test "まだ終わっていないチェックは、終わったチェックより新しいとみなさない" do
    runs = [check("gitleaks", "success", ~U[2027-01-01 01:10:00Z]), check("gitleaks", nil, nil)]

    {:ok, record} = PullRequest.build(pull(), activity(%{check_runs: runs}))
    assert record["checks_passed_at"] == "2027-01-01T01:10:00Z"
  end

  test "マージせずに閉じた PR も記録する" do
    {:ok, record} = PullRequest.build(pull(merged: false), activity())
    assert record["merged"] == false
  end
end
