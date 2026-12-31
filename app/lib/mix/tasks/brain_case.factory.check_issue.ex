defmodule Mix.Tasks.BrainCase.Factory.CheckIssue do
  @shortdoc "Issue の本文に、テンプレートの見出しと必須の欄がそろっているかを確かめる"

  @moduledoc """
  GitHub の issues のイベントを読み、Issue の本文に、テンプレートの見出しと必須の欄が
  そろっているかを確かめて、結果を JSON のファイルに書く (BrainCase.Factory.IssueCheck)。

      mix brain_case.factory.check_issue --event "$GITHUB_EVENT_PATH" --output result.json

  - `--event`: issues のイベントの JSON (GitHub Actions の GITHUB_EVENT_PATH)
  - `--output`: 結果を書くファイル
  - `--templates`: Issue テンプレートのディレクトリ (既定は ../.github/ISSUE_TEMPLATE。app/ から見た場所)

  結果は次の形。コメントとラベルは .github/scripts/report-issue-check.sh が付ける。

  - `{"status": "skipped", "reason": "..."}`: 見ない Issue
  - `{"status": "complete", "comment": "...", "worker_label": ...}`: そろっている (前のコメントがあれば、この文面に書き換える)
  - `{"status": "incomplete", "comment": "...", "worker_label": ...}`: 欠けがある

  `worker_label` は、本文の「担い手」の欄から読んだ担い手のラベル (`worker:factory` など。
  BrainCase.Factory.IssueCheck.Worker)。読めなければ null で、ラベルを付け外ししない。

  欠けがあっても成功で終わる (知らせるだけで止めない)。イベントやテンプレートが読めないときは失敗で終わる。
  """

  use Mix.Task

  alias BrainCase.Factory.IssueCheck
  alias BrainCase.Factory.IssueCheck.Comment
  alias BrainCase.Factory.IssueCheck.Event
  alias BrainCase.Factory.IssueCheck.TemplateDir
  alias BrainCase.Factory.IssueCheck.Worker
  alias BrainCase.Factory.IssueEventTask

  # yaml_elixir (yamerl) のアプリケーションを動かしてから読む
  @requirements ["app.start"]

  @switches [event: :string, output: :string, templates: :string]
  @default_templates "../.github/ISSUE_TEMPLATE"
  @usage "mix brain_case.factory.check_issue --event <イベントの JSON> --output <結果の JSON> [--templates <ディレクトリ>]"

  @impl Mix.Task
  def run(args) do
    opts = IssueEventTask.parse_args!(args, @switches, @usage)

    issue =
      opts[:event] |> IssueEventTask.read_event!() |> Event.parse() |> IssueEventTask.ok!()

    templates =
      opts
      |> Keyword.get(:templates, @default_templates)
      |> TemplateDir.load()
      |> IssueEventTask.ok!()

    result = issue |> IssueCheck.check(templates) |> to_output(issue)
    IssueEventTask.write_result!(opts[:output], result, "issue check")
  end

  defp to_output({:skipped, reason}, _issue), do: %{"status" => "skipped", "reason" => reason}

  defp to_output({:complete, template} = result, issue),
    do: %{
      "status" => "complete",
      "comment" => Comment.render(result),
      "worker_label" => Worker.label(issue, template)
    }

  defp to_output({:incomplete, template, _problems} = result, issue),
    do: %{
      "status" => "incomplete",
      "comment" => Comment.render(result),
      "worker_label" => Worker.label(issue, template)
    }
end
