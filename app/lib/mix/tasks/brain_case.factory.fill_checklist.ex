defmodule Mix.Tasks.BrainCase.Factory.FillChecklist do
  @shortdoc "マージされた工場の PR と人の PR の本文で、Issue のチェックボックスを埋める"

  @moduledoc """
  工場の PR か人の PR がマージされたときの pull_request のイベントと、PR とつないだ Issue (REST API の JSON) を読み、
  PR の本文で満たしたとした項目に当たる、Issue のチェックボックスを埋める (BrainCase.Factory.ChecklistFill。#54)。

      mix brain_case.factory.fill_checklist --event "$GITHUB_EVENT_PATH" --issue issue.json \\
        --output result.json --output-body body.md

  埋めた後の Issue の本文を `--output-body` のファイルに、結果を `--output` の JSON に書く。
  Issue の本文の書き換え、コメント、閉じることは .github/scripts/report-factory-checklist.sh が行う。

  - `{"status": "skipped", "reason": "..."}`: マージされていない PR か、つないだ番号が PR のもの (Issue ではない)
    (本文のファイルは書かない)
  - `{"status": "complete" | "incomplete", "filled": 数, "not_applicable": 数, "remaining": 数, "comment": "..."}`:
    埋めた。complete は残りがないこと

  ファイルが読めないか、形が違うときは失敗で終わる。
  """

  use Mix.Task

  alias BrainCase.Factory.ChecklistFill
  alias BrainCase.Factory.ChecklistFill.Issue
  alias BrainCase.Factory.ChecklistFill.PullRequest
  alias BrainCase.Factory.MixTask

  @switches [event: :string, issue: :string, output: :string, output_body: :string]
  @required [:event, :issue, :output, :output_body]
  @usage "mix brain_case.factory.fill_checklist --event <PR のイベントの JSON> --issue <Issue の JSON> " <>
           "--output <結果の JSON> --output-body <埋めた本文>"

  @impl Mix.Task
  def run(args) do
    opts = MixTask.parse_args!(args, @switches, @usage, @required)

    pull_request =
      opts[:event] |> MixTask.read_file!() |> PullRequest.parse() |> MixTask.ok!()

    issue = opts[:issue] |> MixTask.read_file!() |> Issue.parse() |> MixTask.ok!()

    result = pull_request |> ChecklistFill.run(issue) |> to_output(opts[:output_body])

    MixTask.write_result!(opts[:output], result, "fill checklist")
  end

  defp to_output({:skipped, reason}, _body_path), do: %{"status" => "skipped", "reason" => reason}

  defp to_output({:filled, result}, body_path) do
    File.write!(body_path, result.body)

    %{
      "status" => if(result.remaining == 0, do: "complete", else: "incomplete"),
      "filled" => result.filled,
      "not_applicable" => result.not_applicable,
      "remaining" => result.remaining,
      "comment" => ChecklistFill.comment(result)
    }
  end
end
