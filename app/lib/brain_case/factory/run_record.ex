defmodule BrainCase.Factory.RunRecord do
  @moduledoc """
  工場のワークフローの実行の1回の試行から、エージェントの実行の記録 (`runs`。templates/brain/README.md の
  「工場の実行の記録」) の行を作る。

  1回の試行には、実装とレビューのように、エージェントのジョブが複数ある。ジョブの情報
  (`BrainCase.Factory.RunRecord.Meta`。工場のワークフローがエージェントを動かす前に書く) があるジョブごとに1行作る。
  エージェントの step が動かなかったジョブ (飛ばされた、始まる前に取り消された) と、前の試行から引き継いだジョブ
  (失敗したジョブだけを動かし直したときの、動かし直していないジョブ。エージェントの step が、試行が始まる前に
  始まっている) は、行を作らず、理由を返す。引き継いだジョブは、前の試行の行にもうあるので、同じ作業を2回数えない。

  値の出どころ:

  - GitHub が付ける値 (工場は書き換えられない): 実行の ID と試行の番号、ジョブと step の結果と時刻、PR
  - ジョブの情報 (エージェントが動く前に書く): 実行の種類、Issue と PR の番号、エージェントの step の名前と時間の上限
  - エージェントの申告の値 (`BrainCase.Factory.RunRecord.Agent`): ターン数、見積もりの額、モデル、
    上限 (ターン数、予算) に当たったか。ないときは null にする

  結果 (`result`) は、次の順に決める。

  1. 申告の `subtype` が `error_max_turns` なら `max_turns`、`error_max_budget_usd` なら `max_budget`
  2. エージェントの step が、時間の上限まで動いたら `timeout`
  3. ジョブか step が取り消されたら `cancelled`
  4. 実装は、エージェントの step が成功し、実行中に PR ができたら `success`、できなかったら `no_pr`
  5. 修正とレビューは、ジョブが成功したら `success`
  6. ほかは `error`

  実装の PR は、PR の一覧から、工場の App が作り、ブランチの名前が `claude/issue-<Issue の番号>-` で始まり、
  エージェントの step が始まってからジョブが終わるまでに作ったものを探す。
  ブランチの名前は、工場のワークフローの Claude Code の Action が、起動した Issue の番号から作る
  (`factory-merged.yml` と同じ読み方)。

  公開の API (ソフトウェアアーキテクチャの ADR の決まり3): 工場の機能 (`BrainCase.Factory`) の外にある、
  工場の Mix のタスク (`mix brain_case.factory.record_runs`) から呼ぶ。
  """

  alias BrainCase.Factory.Record
  alias BrainCase.Factory.RecordInput
  alias BrainCase.Factory.RunRecord.Agent
  alias BrainCase.Factory.RunRecord.Job
  alias BrainCase.Factory.RunRecord.Meta
  alias BrainCase.Factory.RunRecord.Pull
  alias BrainCase.Factory.RunRecord.Run

  @implement "implement"
  @not_run [nil, "skipped"]

  @typedoc "行を作らなかったジョブと、その理由"
  @type skipped :: %{required(String.t()) => String.t()}

  @doc "実行の記録の行と、行を作らなかったジョブを返す"
  @spec build(Run.t(), [Job.t()], [Meta.t()], [Agent.t()], [Pull.t()]) :: %{
          records: [Record.t()],
          skipped: [skipped()]
        }
  def build(%Run{} = run, jobs, metas, agents, pulls) do
    results = Enum.map(metas, &build_one(&1, run, jobs, agents, pulls))

    %{
      records: for({:ok, record} <- results, do: record),
      skipped: for({:skipped, skipped} <- results, do: skipped)
    }
  end

  defp build_one(%Meta{} = meta, run, jobs, agents, pulls) do
    with {:ok, job} <- find_job(jobs, meta),
         {:ok, step} <- find_agent_step(job, meta),
         {:ok, started_at, finished_at} <- times(step, job),
         :ok <- this_attempt(started_at, run) do
      agent = Enum.find(agents, &(&1.job_type == meta.job_type))
      pr_number = pr_number(meta, pulls, started_at, job.completed_at || finished_at)
      timing = %{started_at: started_at, finished_at: finished_at}
      {:ok, record(meta, run, job, step, agent, pr_number, timing)}
    else
      {:skipped, reason} -> {:skipped, %{"job_type" => meta.job_type, "reason" => reason}}
    end
  end

  defp record(meta, run, job, step, agent, pr_number, timing) do
    %{
      "schema" => Record.schema(),
      "issue_number" => meta.issue_number,
      "pr_number" => pr_number,
      "run_id" => run.id,
      "run_attempt" => run.attempt,
      "job_type" => meta.job_type,
      "result" => result(meta, job, step, agent, pr_number, timing),
      "turns" => agent && agent.turns,
      "cost_usd" => agent && agent.cost_usd,
      "model" => agent && agent.model,
      "started_at" => RecordInput.format_time(timing.started_at),
      "finished_at" => RecordInput.format_time(timing.finished_at)
    }
  end

  defp find_job(jobs, meta) do
    case Enum.find(jobs, &(&1.job_type == meta.job_type)) do
      nil -> {:skipped, "ジョブがない"}
      job -> {:ok, job}
    end
  end

  defp find_agent_step(job, meta) do
    case Enum.find(job.steps, &(&1.name == meta.agent_step)) do
      nil -> {:skipped, "エージェントの step (#{meta.agent_step}) がない"}
      %{conclusion: conclusion} when conclusion in @not_run -> {:skipped, "エージェントの step が動いていない"}
      step -> {:ok, step}
    end
  end

  defp times(%{started_at: nil}, _job), do: {:skipped, "エージェントの step の始まった時刻がない"}

  defp times(step, job) do
    case step.completed_at || job.completed_at do
      nil -> {:skipped, "エージェントの step の終わった時刻がない"}
      finished_at -> {:ok, step.started_at, finished_at}
    end
  end

  defp this_attempt(started_at, %Run{started_at: attempt_started_at}) do
    if DateTime.compare(started_at, attempt_started_at) == :lt,
      do: {:skipped, "前の試行から引き継いだジョブ"},
      else: :ok
  end

  defp pr_number(%Meta{pr_number: pr_number}, _pulls, _from, _to) when is_integer(pr_number),
    do: pr_number

  defp pr_number(%Meta{job_type: @implement, issue_number: issue}, pulls, from, to)
       when is_integer(issue) do
    prefix = "claude/issue-#{issue}-"

    pulls
    |> Enum.filter(fn pull ->
      pull.author == Record.factory_login() and String.starts_with?(pull.head_ref, prefix) and
        within?(pull.created_at, from, to)
    end)
    |> Enum.min_by(& &1.created_at, DateTime, fn -> nil end)
    |> then(&(&1 && &1.number))
  end

  defp pr_number(_meta, _pulls, _from, _to), do: nil

  defp within?(time, from, to),
    do: DateTime.compare(time, from) != :lt and DateTime.compare(time, to) != :gt

  defp result(meta, job, step, agent, pr_number, timing) do
    subtype = agent && agent.subtype

    cond do
      subtype == "error_max_turns" -> "max_turns"
      subtype == "error_max_budget_usd" -> "max_budget"
      timed_out?(meta, timing) -> "timeout"
      "cancelled" in [job.conclusion, step.conclusion] -> "cancelled"
      meta.job_type == @implement -> implement_result(step, pr_number)
      job.conclusion == "success" -> "success"
      true -> "error"
    end
  end

  defp timed_out?(meta, %{started_at: started_at, finished_at: finished_at}),
    do: DateTime.diff(finished_at, started_at) >= meta.agent_timeout_minutes * 60

  defp implement_result(%{conclusion: "success"}, nil), do: "no_pr"
  defp implement_result(%{conclusion: "success"}, _pr_number), do: "success"
  defp implement_result(_step, _pr_number), do: "error"
end
