defmodule Mix.Tasks.BrainCase.CheckChecklist do
  @shortdoc "完了で閉じた Issue に、埋めていないチェックボックスが残っていないかを確かめる"

  @moduledoc """
  GitHub の issues のイベントを読み、完了で閉じた Issue に、埋めていないチェックボックスが
  残っていないかを確かめて、結果を JSON のファイルに書く (BrainCase.IssueChecklist)。

      mix brain_case.check_checklist --event "$GITHUB_EVENT_PATH" --output result.json

  結果は次の形。開き直し、コメント、ラベルは .github/scripts/report-issue-checklist.sh が行う。

  - `{"status": "skipped", "reason": "..."}`: 見ない Issue
  - `{"status": "complete", "comment": "..."}`: すべて埋まっている
  - `{"status": "incomplete", "comment": "..."}`: 埋めていないものがある

  埋めていないものがあっても成功で終わる。イベントが読めないときは失敗で終わる。
  """

  use Mix.Task

  alias BrainCase.IssueChecklist

  @switches [event: :string, output: :string]
  @usage "mix brain_case.check_checklist --event <イベントの JSON> --output <結果の JSON>"

  @impl Mix.Task
  def run(args) do
    opts = parse_args!(args)

    result =
      opts[:event]
      |> read!()
      |> IssueChecklist.check()
      |> ok!()
      |> to_output()

    File.write!(opts[:output], JSON.encode!(result))
    Mix.shell().info("issue checklist: #{result["status"]}")
  end

  defp parse_args!(args) do
    case OptionParser.parse(args, strict: @switches) do
      {opts, [], []} ->
        if opts[:event] && opts[:output],
          do: opts,
          else: Mix.raise("--event と --output が要る。使い方: #{@usage}")

      {_opts, _rest, invalid} ->
        Mix.raise("知らない引数がある (#{inspect(invalid)})。使い方: #{@usage}")
    end
  end

  defp read!(path) do
    case File.read(path) do
      {:ok, json} -> json
      {:error, reason} -> Mix.raise("#{path}: イベントのファイルを読めない (#{:file.format_error(reason)})")
    end
  end

  defp ok!({:ok, value}), do: value
  defp ok!({:error, message}), do: Mix.raise(message)

  defp to_output({:skipped, reason}), do: %{"status" => "skipped", "reason" => reason}

  defp to_output(:complete),
    do: %{"status" => "complete", "comment" => IssueChecklist.comment(:complete)}

  defp to_output({:incomplete, _lines} = result),
    do: %{"status" => "incomplete", "comment" => IssueChecklist.comment(result)}
end
