defmodule Mix.Tasks.BrainCase.CheckIssue do
  @shortdoc "Issue の本文に、テンプレートの見出しと必須の欄がそろっているかを確かめる"

  @moduledoc """
  GitHub の issues のイベントを読み、Issue の本文に、テンプレートの見出しと必須の欄が
  そろっているかを確かめて、結果を JSON のファイルに書く (BrainCase.IssueCheck)。

      mix brain_case.check_issue --event "$GITHUB_EVENT_PATH" --output result.json

  - `--event`: issues のイベントの JSON (GitHub Actions の GITHUB_EVENT_PATH)
  - `--output`: 結果を書くファイル
  - `--templates`: Issue テンプレートのディレクトリ (既定は ../.github/ISSUE_TEMPLATE。app/ から見た場所)

  結果は次の形。コメントとラベルは .github/scripts/report-issue-check.sh が付ける。

  - `{"status": "skipped", "reason": "..."}`: 見ない Issue
  - `{"status": "complete", "comment": "..."}`: そろっている (前のコメントがあれば、この文面に書き換える)
  - `{"status": "incomplete", "comment": "..."}`: 欠けがある

  欠けがあっても成功で終わる (知らせるだけで止めない)。イベントやテンプレートが読めないときは失敗で終わる。
  """

  use Mix.Task

  alias BrainCase.IssueCheck
  alias BrainCase.IssueCheck.Comment
  alias BrainCase.IssueCheck.Event
  alias BrainCase.IssueCheck.Template

  # yaml_elixir (yamerl) のアプリケーションを動かしてから読む
  @requirements ["app.start"]

  @switches [event: :string, output: :string, templates: :string]
  @default_templates "../.github/ISSUE_TEMPLATE"
  @usage "mix brain_case.check_issue --event <イベントの JSON> --output <結果の JSON> [--templates <ディレクトリ>]"

  @impl Mix.Task
  def run(args) do
    opts = parse_args!(args)

    issue = opts[:event] |> read!() |> Event.parse() |> ok!()

    templates =
      opts |> Keyword.get(:templates, @default_templates) |> Template.load_dir() |> ok!()

    result = issue |> IssueCheck.check(templates) |> to_output()
    File.write!(opts[:output], JSON.encode!(result))
    Mix.shell().info("issue check: #{result["status"]}")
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

  defp to_output({:complete, _template} = result),
    do: %{"status" => "complete", "comment" => Comment.render(result)}

  defp to_output({:incomplete, _template, _problems} = result),
    do: %{"status" => "incomplete", "comment" => Comment.render(result)}
end
