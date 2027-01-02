defmodule BrainCase.Factory.Record.PullRequest do
  @moduledoc """
  閉じた工場の PR から、PR の記録 (`pull_requests`。templates/brain/README.md の「工場の実行の記録」) の1行を作る。
  記録の全体の流れは `BrainCase.Factory.Record` にある。

  1行は、閉じた PR 1つの記録である。値は PR のほかに、PR とつないだ Issue のラベルの出来事 (工場が実装を始めてよい
  印を付けた時刻) からも作る。Issue の番号は、PR のブランチの名前 (`claude/issue-<番号>-`) から読む
  (工場の PR のときの `factory-merged.yml` (`BrainCase.Factory.LinkedIssue`) と同じ読み方。エージェントが書く本文からは読まない)。
  どの値も GitHub が付けるもの (`BrainCase.Factory.Record.GitHub.*`) から作るので、工場のエージェントは書き換えられない。

  - 工場の PR (作ったのが工場の App) で、閉じていて、ブランチの名前から Issue の番号が読めるものだけを記録する。
    ほかは、行を作らず理由を返す
  - `fix_requests`: PR を閉じるまでの、人が工場に修正を頼んだコメントの数。頼み方は、修正のワークフロー
    (`factory-fix.yml`) の起動の条件と同じにする (人 (`User`) が書いた、リポジトリの `OWNER`、`MEMBER`、
    `COLLABORATOR` のコメントで、本文が `@braincase-factory` で始まる。大文字と小文字は区別しない)
  - `human_pushes`: PR のコミットのうち、作り手が工場の App ではないものの数
  - `ready_at`: Issue に `factory:ready` を付けた出来事のうち、PR を作る前で最も新しいものの時刻
  - `checks_passed_at`: PR の先頭のコミットで、必須のチェックがすべて通った時刻 (通ったもののうち最も遅い時刻)。
    必須のチェックごとに最も新しいチェックを見て、結果が `success`、`skipped`、`neutral` なら通ったとする
    (飛ばしたジョブは成功の扱いになる。brain/policy/constraints-and-settings.md の品質)。出どころ (`integration_id`)
    が決まっている必須のチェックは、その App のチェックだけを見る。1つでも通っていないか、必須のチェックがなければ null

  公開の API (ソフトウェアアーキテクチャの ADR の決まり3): 工場の機能 (`BrainCase.Factory`) の外にある、
  記録の Mix のタスク (`mix brain_case.factory.record_pull_request`) から呼ぶ。
  """

  alias BrainCase.Factory.Record
  alias BrainCase.Factory.Record.GitHub
  alias BrainCase.Factory.Record.Input

  # 工場の値 (brain/policy/constraints-and-settings.md)。工場のワークフローと同じ値にする
  @fix_prefix "@braincase-factory"
  @associations ~w(OWNER MEMBER COLLABORATOR)
  @passed ~w(success skipped neutral)
  @branch ~r/^claude\/issue-([0-9]+)-/

  @typedoc """
  PR の記録に使う、PR に関係するもの (PR とつないだ Issue のラベルの出来事、コメント、コミット、チェック)。
  利用状況 (`BrainCase.Factory.Activity`) と読み違えないよう、`activity` とは呼ばない
  """
  @type related :: %{
          label_events: [GitHub.LabelEvent.t()],
          comments: [GitHub.Comment.t()],
          commits: [GitHub.Commit.t()],
          required_checks: [GitHub.RequiredCheck.t()],
          check_runs: [GitHub.CheckRun.t()]
        }

  @doc "PR の記録の1行を作る。記録しない PR なら、理由を返す"
  @spec build(GitHub.PullRequest.t(), related()) :: {:ok, Record.t()} | {:skipped, String.t()}
  def build(%GitHub.PullRequest{} = pull, related) do
    with :ok <- factory_pr(pull),
         {:ok, closed_at} <- closed_at(pull),
         {:ok, issue_number} <- issue_number(pull) do
      {:ok,
       %{
         "schema" => Record.schema(),
         "issue_number" => issue_number,
         "pr_number" => pull.number,
         "merged" => pull.merged,
         "fix_requests" => Enum.count(related.comments, &fix_request?(&1, closed_at)),
         "human_pushes" => Enum.count(related.commits, &(&1.author != Record.factory_login())),
         "ready_at" => Input.format_time(ready_at(related.label_events, pull.created_at)),
         "opened_at" => Input.format_time(pull.created_at),
         "checks_passed_at" =>
           Input.format_time(checks_passed_at(related.required_checks, related.check_runs)),
         "closed_at" => Input.format_time(closed_at)
       }}
    end
  end

  defp factory_pr(%GitHub.PullRequest{author: author}) do
    if author == Record.factory_login(), do: :ok, else: {:skipped, "工場の PR ではない"}
  end

  defp closed_at(%GitHub.PullRequest{closed_at: nil}), do: {:skipped, "PR が閉じていない"}
  defp closed_at(%GitHub.PullRequest{closed_at: closed_at}), do: {:ok, closed_at}

  defp issue_number(%GitHub.PullRequest{head_ref: head_ref}) do
    case Regex.run(@branch, head_ref, capture: :all_but_first) do
      [number] -> {:ok, String.to_integer(number)}
      nil -> {:skipped, "PR のブランチの名前 (#{head_ref}) から、Issue の番号が分からない"}
    end
  end

  defp fix_request?(%GitHub.Comment{} = comment, closed_at) do
    comment.user_type == "User" and comment.association in @associations and
      String.starts_with?(String.downcase(comment.body), @fix_prefix) and
      DateTime.compare(comment.at, closed_at) != :gt
  end

  defp ready_at(label_events, opened_at) do
    label_events
    |> Enum.filter(
      &(&1.label == Record.ready_label() and DateTime.compare(&1.at, opened_at) != :gt)
    )
    |> Enum.max_by(& &1.at, DateTime, fn -> nil end)
    |> then(&(&1 && &1.at))
  end

  defp checks_passed_at([], _check_runs), do: nil

  defp checks_passed_at(required_checks, check_runs) do
    times = Enum.map(required_checks, &passed_at(&1, check_runs))

    if Enum.all?(times, & &1), do: Enum.max(times, DateTime), else: nil
  end

  defp passed_at(required, check_runs) do
    check_runs
    |> Enum.filter(&(&1.name == required.context and source?(&1, required)))
    |> Enum.max_by(&(&1.completed_at || ~U[0000-01-01 00:00:00Z]), DateTime, fn -> nil end)
    |> case do
      %GitHub.CheckRun{conclusion: conclusion, completed_at: %DateTime{} = at}
      when conclusion in @passed ->
        at

      _other ->
        nil
    end
  end

  defp source?(_check_run, %GitHub.RequiredCheck{integration_id: nil}), do: true
  defp source?(check_run, %GitHub.RequiredCheck{integration_id: id}), do: check_run.app_id == id
end
