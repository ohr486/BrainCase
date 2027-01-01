defmodule Mix.Tasks.BrainCase.Factory.CheckChecklist do
  @shortdoc "完了で閉じた Issue に、埋めていないチェックボックスが残っていないかを確かめる"

  @moduledoc """
  GitHub の issues のイベントを読み、完了で閉じた Issue に、埋めていないチェックボックスが
  残っていないかを確かめて、結果を JSON のファイルに書く (BrainCase.Factory.IssueChecklist)。

      mix brain_case.factory.check_checklist --event "$GITHUB_EVENT_PATH" --output result.json

  結果は次の形。開き直し、コメント、ラベルは .github/scripts/report-issue-checklist.sh が行う。

  - `{"status": "skipped", "reason": "..."}`: 見ない Issue
  - `{"status": "complete", "comment": "..."}`: すべて埋まっている
  - `{"status": "incomplete", "comment": "..."}`: 埋めていないものがある

  埋めていないものがあっても成功で終わる。イベントが読めないときは失敗で終わる。
  """

  use Mix.Task

  alias BrainCase.Factory.IssueChecklist
  alias BrainCase.Factory.IssueChecklist.Event
  alias BrainCase.Factory.MixTask

  @switches [event: :string, output: :string]
  @required [:event, :output]
  @usage "mix brain_case.factory.check_checklist --event <イベントの JSON> --output <結果の JSON>"

  @impl Mix.Task
  def run(args) do
    opts = MixTask.parse_args!(args, @switches, @usage, @required)

    result =
      opts[:event]
      |> MixTask.read_file!()
      |> Event.parse()
      |> MixTask.ok!()
      |> IssueChecklist.check()
      |> to_output()

    MixTask.write_result!(opts[:output], result, "issue checklist")
  end

  defp to_output({:skipped, reason}), do: %{"status" => "skipped", "reason" => reason}

  defp to_output(:complete),
    do: %{"status" => "complete", "comment" => IssueChecklist.comment(:complete)}

  defp to_output({:incomplete, _lines} = result),
    do: %{"status" => "incomplete", "comment" => IssueChecklist.comment(result)}
end
