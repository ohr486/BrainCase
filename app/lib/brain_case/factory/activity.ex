defmodule BrainCase.Factory.Activity do
  @moduledoc """
  利用状況 (GitHub の出来事) の行を決める。形と数え方の正本は templates/brain/README.md の「利用状況」である。

  ## 取り込みの流れと、モジュールの関係

  取り込みのワークフロー (`.github/workflows/activity-record.yml`) が、1日に1回 (と、人が期間を決めて動かしたとき)、
  次の順に動かす。Elixir は GitHub に通信しない (工場の判断の ADR)。

  1. ワークフローが、GitHub の API の JSON (Issue と PR の一覧、PR の一覧、Issue の出来事、コメント、行へのコメント、
     レビュー) を集めて、ファイルに置く (読むだけのトークン)
  2. `mix brain_case.factory.record_activity`: JSON を `BrainCase.Factory.Activity.GitHub.*` の構造体にし、このモジュールが、
     期間の中に起きた出来事の行を決める
  3. `mix brain_case.factory.append_records --kind activity_events`: `BrainCase.Factory.Record` が、記録のファイル
     (`activity/events/<月>.jsonl`) に、まだない行 (`event_id` が同じ行がないもの) だけを決め、タスクが書き足す
  4. ワークフローが、記録だけのブランチに commit して push する (記録の App)

  ## 決まり

  - 自由記述 (タイトル、本文、コメントの本文) とアカウント名は、行に書かない。本文は、PR の `Issue: #<番号>` の行と、
    工場のレビューの印を読むためだけに、境界 (`BrainCase.Factory.Activity.GitHub.*`) で読み、構造体に残さない
  - 役目 (`actor_role`) は `role/1` で決める
  - 作業の Issue (`work_issue`): Issue の出来事はその Issue。PR の出来事は、工場の PR のブランチの名前
    (`claude/issue-<番号>-...`)、本文の `Issue: #<番号>` の行、ほかのブランチの名前 (`<type>/<番号>-...`。type は CLAUDE.md のコミットの種類) の順に読む
  - 作業者 (`worker`): 作業の Issue の、取り込むときの `worker:*` のラベル。1つだけ付いているときに書く
  - 外の人の fork の PR も、ブランチの名前と本文の行から作業の Issue を読む (偽れるが、受け入れる。README の「利用状況」)
  - マージした PR に GitHub が付ける `closed` の出来事は、`pr_merged` と組になるので書かない。2つの時刻は1秒ずれることが
    あるので、時刻では組にせず、マージした PR の最後の `closed` を組とみなす (マージした PR は開き直せない)。そのため、
    Issue の出来事は期間で絞らずに全部渡す
  - レビューは、取り込むときの状態を書く。下書き (状態が `PENDING` か、出した時刻がないもの) は書かない

  ## 置き場所

  工場の守りの場所 (`BrainCase.Factory`。工場のエージェントが編集できない所) に置くのは、工場が自分の指標を書き換えられない
  ようにするためである (脳の置き場所の ADR の「結果」、L-4)。中身は工場の作業に限らず、人と手元のエージェントの作業も含む。

  公開の API (ソフトウェアアーキテクチャの ADR の決まり3): 利用状況の Mix のタスク (`mix brain_case.factory.record_activity`)
  から呼ぶ。
  """

  alias BrainCase.Factory.Activity.GitHub.Account
  alias BrainCase.Factory.Activity.GitHub.Comment
  alias BrainCase.Factory.Activity.GitHub.Issue
  alias BrainCase.Factory.Activity.GitHub.IssueEvent
  alias BrainCase.Factory.Activity.GitHub.Review
  alias BrainCase.Factory.Activity.GitHub.ReviewComment
  alias BrainCase.Factory.Activity.Snapshot
  alias BrainCase.Factory.IssueCheck.Worker
  alias BrainCase.Factory.Record
  alias BrainCase.Factory.Record.Input

  # GitHub Actions のワークフローのトークン (GITHUB_TOKEN) で動いたときのログイン名
  @workflow_login "github-actions[bot]"

  # 名前を書くラベル (工場と Issue の仕組みのラベル。templates/labels/)。ほかは other にする
  @label_prefixes ~w(type: needs: factory: worker:)

  # 作業者のラベルと、記録に書く値 (ラベルから `worker:` を外したもの)。ラベルの一覧は、Issue の確かめと同じものを使う
  @workers Map.new(Worker.labels(), &{&1, String.replace_prefix(&1, "worker:", "")})

  # レビューの状態 (GitHub の API の値) と、記録に書く値。PENDING (下書き) は書かない
  @review_states %{
    "APPROVED" => "approved",
    "CHANGES_REQUESTED" => "changes_requested",
    "COMMENTED" => "commented",
    "DISMISSED" => "dismissed"
  }

  @factory_branch ~r/^claude\/issue-(\d+)-/
  # 作業ブランチの名前 (<type>/<番号>-...)。type は CLAUDE.md のコミットと PR のタイトルの種類に限る
  # (release/2027-01-02 のような、種類でない名前の数字を作業の Issue と読まないため)
  @work_branch ~r/^(?:feat|fix|refactor|docs|test|chore|perf|ci)\/(\d+)-/

  @typedoc "書かなかった出来事と理由 (ワークフローがログに出す)"
  @type skipped :: %{required(String.t()) => String.t()}

  @doc """
  期間 (`from` 以上、`to` より前) に起きた出来事の行を、起きた時刻の順に返す。書けなかった出来事は、理由を添えて返す。
  決まりで書かないもの (ほかの種類の Issue の出来事、マージと組の `closed`、下書きのレビュー) は、理由を返さない。
  """
  @spec rows(Snapshot.t(), DateTime.t(), DateTime.t()) :: {[Record.t()], [skipped()]}
  def rows(%Snapshot{} = snapshot, from, to) do
    context = %{
      issues: Map.new(snapshot.issues, &{&1.number, &1}),
      pull_requests: Map.new(snapshot.pull_requests, &{&1.number, &1})
    }

    in_range =
      (opened(snapshot.issues) ++
         issue_events(snapshot.issue_events) ++
         comments(snapshot.comments, context) ++
         review_comments(snapshot.review_comments) ++
         reviews(snapshot.reviews))
      |> Enum.filter(&in_range?(&1, from, to))

    records =
      for({:ok, event} <- in_range, do: row(event, context))
      |> Enum.sort_by(&{&1["occurred_at"], &1["event_id"]})

    skipped = for {:skip, _at, reason} <- in_range, do: %{"reason" => reason}
    {records, skipped}
  end

  @doc """
  アカウントの役目。工場の App のログイン名 (`BrainCase.Factory.Record.factory_login/0`) は `factory`、
  `github-actions[bot]` は `workflow`、ほかの種類が `Bot` のアカウントは `bot`、ほかは `human`
  (人と手元のエージェントは、同じ人のアカウントで操作するので分けない)。アカウントが分からない (API が動かしたものを
  `null` で返す) ときは nil。消えたアカウントは、GitHub が多くの場合 `ghost` (種類は `User`) で返すので `human` になる
  """
  @spec role(Account.t() | nil) :: String.t() | nil
  def role(nil), do: nil

  def role(%Account{login: login, type: type}) do
    cond do
      login == Record.factory_login() -> "factory"
      login == @workflow_login -> "workflow"
      type == "Bot" -> "bot"
      true -> "human"
    end
  end

  # --- 出来事を集める。{:ok, 出来事} か {:skip, 時刻, 理由} にする

  defp opened(issues) do
    Enum.map(issues, fn %Issue{} = issue ->
      event = if issue.pull_request?, do: "pr_opened", else: "issue_opened"

      event(event, "#{event}:#{issue.number}", issue.pull_request?, issue.number, issue.author,
        at: issue.created_at
      )
    end)
  end

  defp issue_events(events) do
    paired = merge_paired_closes(events)
    Enum.flat_map(events, &issue_event(&1, paired))
  end

  defp issue_event(%IssueEvent{event: "closed"} = e, paired) do
    if MapSet.member?(paired, e.id), do: [], else: [from_issue_event(e, prefix(e, "closed"))]
  end

  defp issue_event(%IssueEvent{event: "reopened"} = e, _paired),
    do: [from_issue_event(e, prefix(e, "reopened"))]

  defp issue_event(%IssueEvent{event: "merged", pull_request?: true} = e, _paired),
    do: [from_issue_event(e, "pr_merged")]

  defp issue_event(%IssueEvent{event: "labeled"} = e, _paired),
    do: [from_issue_event(e, "label_added")]

  defp issue_event(%IssueEvent{event: "unlabeled"} = e, _paired),
    do: [from_issue_event(e, "label_removed")]

  defp issue_event(%IssueEvent{}, _paired), do: []

  defp from_issue_event(e, name) do
    event(name, "#{name}:#{e.id}", e.pull_request?, e.number, e.account, at: e.at, label: e.label)
  end

  defp prefix(%IssueEvent{pull_request?: true}, name), do: "pr_" <> name
  defp prefix(%IssueEvent{pull_request?: false}, name), do: "issue_" <> name

  # マージした PR の、最後の closed の出来事の id
  defp merge_paired_closes(events) do
    merged =
      for %IssueEvent{event: "merged", pull_request?: true, number: number} <- events,
          into: MapSet.new(),
          do: number

    events
    |> Enum.filter(
      &(&1.event == "closed" and &1.pull_request? and MapSet.member?(merged, &1.number))
    )
    |> Enum.group_by(& &1.number)
    |> Enum.map(fn {_number, closes} ->
      Enum.max_by(closes, &{DateTime.to_unix(&1.at), &1.id}).id
    end)
    |> MapSet.new()
  end

  defp comments(comments, context) do
    Enum.map(comments, fn %Comment{} = comment ->
      case Map.fetch(context.issues, comment.number) do
        {:ok, %Issue{pull_request?: pull_request?}} ->
          name = comment_event(comment)

          event(name, "#{name}:#{comment.id}", pull_request?, comment.number, comment.author,
            at: comment.at
          )

        :error ->
          {:skip, comment.at,
           "コメント #{comment.id} の Issue か PR (##{comment.number}) が、Issue と PR の一覧にない"}
      end
    end)
  end

  defp comment_event(%Comment{factory_review_marker?: true, author: author}) do
    if role(author) == "factory", do: "factory_review_created", else: "comment_created"
  end

  defp comment_event(%Comment{}), do: "comment_created"

  defp review_comments(comments) do
    Enum.map(comments, fn %ReviewComment{} = comment ->
      event(
        "review_comment_created",
        "review_comment_created:#{comment.id}",
        true,
        comment.number,
        comment.author,
        at: comment.at
      )
    end)
  end

  defp reviews(reviews) do
    Enum.flat_map(reviews, fn
      %Review{state: "PENDING"} ->
        []

      %Review{submitted_at: nil} ->
        []

      %Review{} = review ->
        case Map.fetch(@review_states, review.state) do
          {:ok, state} ->
            [
              event(
                "review_submitted",
                "review_submitted:#{review.id}",
                true,
                review.number,
                review.author,
                at: review.submitted_at,
                review_state: state
              )
            ]

          :error ->
            [{:skip, review.submitted_at, "レビュー #{review.id} の状態が知らない値 (#{review.state})"}]
        end
    end)
  end

  defp event(name, event_id, pull_request?, number, account, opts) do
    {:ok,
     %{
       event: name,
       event_id: event_id,
       kind: if(pull_request?, do: "pull_request", else: "issue"),
       number: number,
       account: account,
       label: Keyword.get(opts, :label),
       review_state: Keyword.get(opts, :review_state),
       at: Keyword.fetch!(opts, :at)
     }}
  end

  defp in_range?({:ok, %{at: at}}, from, to), do: within?(at, from, to)
  defp in_range?({:skip, at, _reason}, from, to), do: within?(at, from, to)

  defp within?(at, from, to),
    do: DateTime.compare(at, from) != :lt and DateTime.compare(at, to) == :lt

  # --- 行にする

  defp row(event, context) do
    work_issue = work_issue(event.kind, event.number, context)

    %{
      "schema" => Record.schema(),
      "event_id" => event.event_id,
      "event" => event.event,
      "kind" => event.kind,
      "number" => event.number,
      "actor_role" => role(event.account),
      "work_issue" => work_issue,
      "worker" => worker(work_issue, context),
      "label" => label(event.label),
      "review_state" => event.review_state,
      "occurred_at" => Input.format_time(event.at)
    }
  end

  defp work_issue("issue", number, _context), do: number

  defp work_issue("pull_request", number, context) do
    case Map.fetch(context.pull_requests, number) do
      {:ok, pull_request} ->
        branch_number(@factory_branch, pull_request.head_ref) || pull_request.issue_line ||
          branch_number(@work_branch, pull_request.head_ref)

      :error ->
        nil
    end
  end

  defp branch_number(pattern, ref) do
    case Regex.run(pattern, ref) do
      [_match, number] -> positive(String.to_integer(number))
      nil -> nil
    end
  end

  defp positive(0), do: nil
  defp positive(number), do: number

  defp worker(nil, _context), do: nil

  defp worker(work_issue, context) do
    with {:ok, %Issue{labels: labels}} <- Map.fetch(context.issues, work_issue),
         [worker] <- labels |> Enum.flat_map(&List.wrap(@workers[&1])) |> Enum.uniq() do
      worker
    else
      _other -> nil
    end
  end

  defp label(nil), do: nil

  defp label(name) do
    if String.starts_with?(name, @label_prefixes), do: name, else: "other"
  end
end
