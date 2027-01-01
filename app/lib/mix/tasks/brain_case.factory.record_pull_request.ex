defmodule Mix.Tasks.BrainCase.Factory.RecordPullRequest do
  @shortdoc "閉じた工場の PR から、PR の記録の行を作る"

  @moduledoc """
  閉じた工場の PR から、PR の記録 (`pull_requests`) の1行を作る (BrainCase.Factory.Record.PullRequest)。
  記録の全体の流れは BrainCase.Factory.Record にある。

      mix brain_case.factory.record_pull_request --pull pull.json --issue-events events.json \\
        --comments comments.json --commits commits.json --rules rules.json --check-runs check-runs.json \\
        --output records.json

  どれも REST API の JSON で、一覧は全部のページを1つの配列にまとめたもの。

  - `--pull`: PR (`GET .../pulls/{pull_number}`)
  - `--issue-events`: PR とつないだ Issue の出来事 (`GET .../issues/{issue_number}/events`)
  - `--comments`: PR のコメント (`GET .../issues/{pull_number}/comments`)
  - `--commits`: PR のコミット (`GET .../pulls/{pull_number}/commits`)
  - `--rules`: PR の向き先のブランチのルール (`GET .../rules/branches/{branch}`)
  - `--check-runs`: PR の先頭のコミットのチェック (`GET .../commits/{ref}/check-runs` の `check_runs`)

  結果を `--output` の JSON に書く。記録のファイルに書き足すのは `mix brain_case.factory.append_records` がする。

  - `{"status": "ok", "records": [記録の行]}`: 記録する
  - `{"status": "skipped", "reason": "...", "records": []}`: 記録しない PR (工場の PR ではない、閉じていないなど)

  ファイルが読めないか、形が違うときは失敗で終わる。
  """

  use Mix.Task

  alias BrainCase.Factory.IssueEventTask
  alias BrainCase.Factory.Record.GitHub
  alias BrainCase.Factory.Record.PullRequest

  @switches [
    pull: :string,
    issue_events: :string,
    comments: :string,
    commits: :string,
    rules: :string,
    check_runs: :string,
    output: :string
  ]
  @required [:pull, :issue_events, :comments, :commits, :rules, :check_runs, :output]
  @usage "mix brain_case.factory.record_pull_request --pull <PR> --issue-events <Issue の出来事> " <>
           "--comments <コメント> --commits <コミット> --rules <ルール> --check-runs <チェック> " <>
           "--output <結果の JSON>"

  @impl Mix.Task
  def run(args) do
    opts = IssueEventTask.parse_args!(args, @switches, @usage, @required)

    pull = read!(opts[:pull], &GitHub.PullRequest.parse/1)

    activity = %{
      label_events: read!(opts[:issue_events], &GitHub.LabelEvent.parse_list/1),
      comments: read!(opts[:comments], &GitHub.Comment.parse_list/1),
      commits: read!(opts[:commits], &GitHub.Commit.parse_list/1),
      required_checks: read!(opts[:rules], &GitHub.RequiredCheck.parse_list/1),
      check_runs: read!(opts[:check_runs], &GitHub.CheckRun.parse_list/1)
    }

    result =
      case PullRequest.build(pull, activity) do
        {:ok, record} -> %{"status" => "ok", "records" => [record]}
        {:skipped, reason} -> %{"status" => "skipped", "reason" => reason, "records" => []}
      end

    IssueEventTask.write_result!(opts[:output], result, "record pull request")
  end

  defp read!(path, parse) do
    case path |> IssueEventTask.read_file!() |> parse.() do
      {:ok, value} -> value
      {:error, message} -> Mix.raise("#{path}: #{message}")
    end
  end
end
