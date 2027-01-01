defmodule Mix.Tasks.BrainCase.Factory.RecordActivity do
  @shortdoc "GitHub の出来事から、利用状況の行を作る"

  @moduledoc """
  GitHub の出来事から、期間の中に起きた出来事の利用状況 (`activity_events`) の行を作る (BrainCase.Factory.Activity)。
  取り込みの全体の流れは BrainCase.Factory.Activity にある。

      mix brain_case.factory.record_activity --issues issues.json --pull-requests pull-requests.json --issue-events events.json \\
        --comments comments.json --review-comments review-comments.json --reviews reviews.json \\
        --from 2027-01-01T00:00:00Z --to 2027-01-02T00:00:00Z --output records.json

  どれも REST API の JSON で、一覧は全部のページを1つの配列にまとめたもの。

  - `--issues`: Issue と PR の一覧 (`GET .../issues?state=all`。全部)
  - `--pull-requests`: PR の一覧 (`GET .../pulls?state=all`。全部)
  - `--issue-events`: Issue の出来事 (`GET .../issues/events`。全部)
  - `--comments`: コメント (`GET .../issues/comments?since=<期間の始め>`)
  - `--review-comments`: 行へのコメント (`GET .../pulls/comments?since=<期間の始め>`)
  - `--reviews`: 期間の始めより後に変わった PR のレビュー (`GET .../pulls/{pull_number}/reviews` を1つの配列にまとめたもの)
  - `--from`、`--to`: 期間 (UTC の時刻。`from` 以上、`to` より前)

  結果を `--output` の JSON に書く。記録のファイルに書き足すのは `mix brain_case.factory.append_records` がする。

      {"status": "ok", "records": [記録の行], "skipped": [{"reason": "..."}, ...]}

  ファイルが読めないか、形が違うか、期間が読めないときは失敗で終わる。
  """

  use Mix.Task

  alias BrainCase.Factory.Activity
  alias BrainCase.Factory.Activity.GitHub
  alias BrainCase.Factory.Activity.Snapshot
  alias BrainCase.Factory.MixTask

  # 期間の時刻の形 (`2027-01-01T00:00:00Z`)
  @time ~r/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}Z$/

  @switches [
    issues: :string,
    pull_requests: :string,
    issue_events: :string,
    comments: :string,
    review_comments: :string,
    reviews: :string,
    from: :string,
    to: :string,
    output: :string
  ]
  @required [
    :issues,
    :pull_requests,
    :issue_events,
    :comments,
    :review_comments,
    :reviews,
    :from,
    :to,
    :output
  ]
  @usage "mix brain_case.factory.record_activity --issues <Issue と PR の一覧> --pull-requests <PR の一覧> " <>
           "--issue-events <Issue の出来事> --comments <コメント> --review-comments <行へのコメント> " <>
           "--reviews <レビュー> --from <始め> --to <終わり> --output <結果の JSON>"

  @impl Mix.Task
  def run(args) do
    opts = MixTask.parse_args!(args, @switches, @usage, @required)
    {from, to} = period!(opts[:from], opts[:to])

    snapshot = %Snapshot{
      issues: read!(opts[:issues], &GitHub.Issue.parse_list/1),
      pull_requests: read!(opts[:pull_requests], &GitHub.PullRequest.parse_list/1),
      issue_events: read!(opts[:issue_events], &GitHub.IssueEvent.parse_list/1),
      comments: read!(opts[:comments], &GitHub.Comment.parse_list/1),
      review_comments: read!(opts[:review_comments], &GitHub.ReviewComment.parse_list/1),
      reviews: read!(opts[:reviews], &GitHub.Review.parse_list/1)
    }

    {records, skipped} = Activity.rows(snapshot, from, to)

    MixTask.write_result!(
      opts[:output],
      %{"status" => "ok", "records" => records, "skipped" => skipped},
      "record activity"
    )
  end

  defp period!(from, to) do
    from = time!(from, "--from")
    to = time!(to, "--to")

    if DateTime.compare(from, to) == :lt,
      do: {from, to},
      else: Mix.raise("--from が --to より前ではない")
  end

  defp time!(value, flag) do
    with true <- Regex.match?(@time, value),
         {:ok, time, 0} <- DateTime.from_iso8601(value) do
      time
    else
      _other -> Mix.raise("#{flag} が UTC の時刻 (2027-01-01T00:00:00Z の形) ではない (#{value})")
    end
  end

  defp read!(path, parse) do
    case path |> MixTask.read_file!() |> parse.() do
      {:ok, value} -> value
      {:error, message} -> Mix.raise("#{path}: #{message}")
    end
  end
end
