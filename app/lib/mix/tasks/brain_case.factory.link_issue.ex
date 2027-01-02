defmodule Mix.Tasks.BrainCase.Factory.LinkIssue do
  @shortdoc "閉じた PR のイベントから、PR とつなぐ Issue を決める"

  @moduledoc """
  PR が閉じたときの pull_request のイベントを読み、PR とつなぐ Issue を決める (BrainCase.Factory.LinkedIssue。#203)。
  `.github/workflows/factory-merged.yml` から呼ぶ。

      mix brain_case.factory.link_issue --event "$GITHUB_EVENT_PATH" --output link.json

  結果を `--output` の JSON に書く。factory は工場の PR か (ラベルを付け替えるのは工場の PR だけ)。

  - `{"status": "found", "factory": true | false, "number": 番号, "reason": null}`: つなぐ Issue が決まった
  - `{"status": "none", "factory": true | false, "number": null, "reason": "..."}`: 決められなかった (何もしない)

  ファイルが読めないか、形が違うときは失敗で終わる。
  """

  use Mix.Task

  alias BrainCase.Factory.LinkedIssue
  alias BrainCase.Factory.LinkedIssue.PullRequest
  alias BrainCase.Factory.MixTask

  @switches [event: :string, output: :string]
  @required [:event, :output]
  @usage "mix brain_case.factory.link_issue --event <PR のイベントの JSON> --output <結果の JSON>"

  @impl Mix.Task
  def run(args) do
    opts = MixTask.parse_args!(args, @switches, @usage, @required)

    result =
      opts[:event]
      |> MixTask.read_file!()
      |> PullRequest.parse()
      |> MixTask.ok!()
      |> LinkedIssue.find()

    MixTask.write_result!(opts[:output], to_output(result), "link issue")
  end

  defp to_output(%{factory: factory, number: number, reason: reason}) do
    %{
      "status" => if(number, do: "found", else: "none"),
      "factory" => factory,
      "number" => number,
      "reason" => reason
    }
  end
end
