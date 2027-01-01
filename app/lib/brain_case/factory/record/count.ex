defmodule BrainCase.Factory.Record.Count do
  @moduledoc """
  工場の実行の記録から、期間を決めて、自律度の昇格の条件 (docs/policy/autonomy.md の「昇格」) と工場の指標を数える。
  何をどう数えるかは、templates/brain/README.md の「工場の実行の記録」の「数え方」の表のとおりにする (正本は表)。
  ここには、表に書いていない決めごとだけを書く。

  - 期間は、始まり (`from`) を含み、終わり (`to`) を含まない
  - 結果待ち (PR を作ったが、その PR の記録がまだない作業) は、期間の終わりより前に実行が終わったものを数える。
    PR がまだ閉じていないか、記録が欠けた作業である
  - リードタイムは、区間ごとに、数と中央値と最大 (秒) にまとめる。時刻が null の区間は数えない
  - コストは、見積もりの額の分からない実行 (`cost_usd` が null) の数も出す (合計から黙って外さない)
  - 割合は、数えるものが 0 のときは nil にする
  - 本番へのリリースと事故は、記録に本番の種類がまだないので、0 とする

  判断は純粋な関数に置き、ファイルは読まない (ソフトウェアアーキテクチャの ADR の決まり2)。
  記録のファイルを読むのは、Mix のタスク (`mix brain_case.factory.count_records`) である。

  公開の API (同じ ADR の決まり3): 記録の Mix のタスク (`mix brain_case.factory.count_records`) から呼ぶ。
  """

  alias BrainCase.Factory.Record.Row.AgentRun
  alias BrainCase.Factory.Record.Row.PullRequest

  @implement "implement"
  @success "success"

  @typedoc "リードタイムの1つの区間。秒。count が 0 なら、中央値と最大は nil"
  @type span :: %{
          count: non_neg_integer(),
          median_seconds: float() | nil,
          max_seconds: integer() | nil
        }

  @typedoc "数えた結果"
  @type t :: %{
          releases: 0,
          incidents: 0,
          intervention: %{
            works: non_neg_integer(),
            intervened: non_neg_integer(),
            rate: float() | nil,
            pending: non_neg_integer()
          },
          auto_updates: non_neg_integer(),
          merged: non_neg_integer(),
          merged_without_fix_rate: float() | nil,
          lead_time: %{until_pr: span(), until_checks: span(), until_merge: span()},
          cost: %{total_usd: number(), runs: non_neg_integer(), unknown: non_neg_integer()}
        }

  @doc "エージェントの実行の記録と PR の記録を、期間 (`from` を含み、`to` を含まない) で数える"
  @spec count([AgentRun.t()], [PullRequest.t()], DateTime.t(), DateTime.t()) :: t()
  def count(runs, pull_requests, %DateTime{} = from, %DateTime{} = to) do
    in_period? = &(DateTime.compare(&1, from) != :lt and DateTime.compare(&1, to) == :lt)
    latest = latest_by_number(pull_requests)
    merged = latest |> Map.values() |> Enum.filter(&(&1.merged and in_period?.(&1.closed_at)))
    without_fix = Enum.reject(merged, &intervened?/1)

    %{
      releases: 0,
      incidents: 0,
      intervention: intervention(runs, latest, in_period?, to),
      auto_updates: length(without_fix),
      merged: length(merged),
      merged_without_fix_rate: rate(length(without_fix), length(merged)),
      lead_time: lead_time(merged),
      cost: cost(Enum.filter(runs, &in_period?.(&1.finished_at)))
    }
  end

  # PR ごとに、閉じた時刻が最も新しい行
  defp latest_by_number(pull_requests) do
    pull_requests
    |> Enum.group_by(& &1.pr_number)
    |> Map.new(fn {number, rows} -> {number, Enum.max_by(rows, & &1.closed_at, DateTime)} end)
  end

  defp intervened?(%PullRequest{} = pr),
    do: pr.fix_requests > 0 or pr.human_pushes > 0 or not pr.merged

  defp intervention(runs, latest, in_period?, to) do
    works = runs |> Enum.filter(&(&1.job_type == @implement)) |> Enum.map(&work(&1, latest))

    decided = for {:decided, at, intervened} <- works, in_period?.(at), do: intervened
    intervened = Enum.count(decided, & &1)

    pending =
      for {:pending, finished_at} <- works, DateTime.compare(finished_at, to) == :lt, do: 1

    %{
      works: length(decided),
      intervened: intervened,
      rate: rate(intervened, length(decided)),
      pending: length(pending)
    }
  end

  # 作業の結果。PR を作らずに止まったか、PR の記録があれば決まる。PR の記録がなければ結果待ち
  defp work(%AgentRun{result: result} = run, _latest) when result != @success,
    do: {:decided, run.finished_at, true}

  defp work(%AgentRun{} = run, latest) do
    case Map.fetch(latest, run.pr_number) do
      {:ok, pr} -> {:decided, pr.closed_at, intervened?(pr)}
      :error -> {:pending, run.finished_at}
    end
  end

  defp lead_time(merged) do
    %{
      until_pr: span(merged, & &1.ready_at, & &1.opened_at),
      until_checks: span(merged, & &1.opened_at, & &1.checks_passed_at),
      until_merge: span(merged, & &1.checks_passed_at, & &1.closed_at)
    }
  end

  defp span(prs, start, finish) do
    # 始まりか終わりの時刻が nil の PR は、フィルタで飛ばす
    seconds =
      for pr <- prs,
          started = start.(pr),
          finished = finish.(pr),
          do: DateTime.diff(finished, started)

    %{count: length(seconds), median_seconds: median(seconds), max_seconds: maximum(seconds)}
  end

  defp median([]), do: nil

  defp median(values) do
    sorted = Enum.sort(values)
    middle = div(length(sorted), 2)

    if rem(length(sorted), 2) == 1,
      do: Enum.at(sorted, middle) / 1,
      else: (Enum.at(sorted, middle - 1) + Enum.at(sorted, middle)) / 2
  end

  defp maximum([]), do: nil
  defp maximum(values), do: Enum.max(values)

  defp cost(runs) do
    known = for %AgentRun{cost_usd: cost} <- runs, cost != nil, do: cost

    %{total_usd: Enum.sum(known), runs: length(runs), unknown: length(runs) - length(known)}
  end

  defp rate(_part, 0), do: nil
  defp rate(part, whole), do: part / whole
end
