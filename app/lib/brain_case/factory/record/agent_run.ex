defmodule BrainCase.Factory.Record.AgentRun do
  @moduledoc """
  工場のワークフローの実行の1回の試行から、エージェントの実行の記録 (`agent_runs`。templates/brain/README.md の
  「工場の実行の記録」) の行を作る。記録の全体の流れは `BrainCase.Factory.Record` にある。

  1回の試行には、実装とレビューのように、エージェントのジョブが複数ある。ジョブの情報
  (`BrainCase.Factory.Record.Workflow.JobInfo`。工場のワークフローがエージェントを動かす前に書く) があるジョブごとに
  1行作る。ジョブは、ジョブの名前の最後の区切り (` / ` の後。呼び出したワークフローのジョブは `review / review` の
  ように、呼んだ側のジョブの名前が前に付く) が、ジョブの情報の実行の種類と同じものを選ぶ。

  エージェントの step が動かなかったジョブ (飛ばされた、始まる前に取り消された) と、前の試行から引き継いだジョブ
  (失敗したジョブだけを動かし直したときの、動かし直していないジョブ。エージェントの step が、試行が始まる前に
  始まっている) は、行を作らず、理由を返す。引き継いだジョブは、前の試行の行にもうあるので、同じ作業を2回数えない。

  値の出どころ:

  - GitHub が付ける値 (`BrainCase.Factory.Record.GitHub.*`。工場は書き換えられない): 実行の ID と試行の番号、
    ジョブと step の結果と時刻、PR
  - ジョブの情報 (エージェントが動く前に書く): 実行の種類、Issue と PR の番号、エージェントの step の名前と時間の上限
  - エージェントの申告 (`BrainCase.Factory.Record.Workflow.AgentReport`): ターン数、見積もりの額、モデル、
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
  記録の Mix のタスク (`mix brain_case.factory.record_agent_runs`) から呼ぶ。
  """

  alias BrainCase.Factory.Record
  alias BrainCase.Factory.Record.GitHub.Job
  alias BrainCase.Factory.Record.GitHub.PullRequest
  alias BrainCase.Factory.Record.GitHub.WorkflowRun
  alias BrainCase.Factory.Record.Input
  alias BrainCase.Factory.Record.Workflow.AgentReport
  alias BrainCase.Factory.Record.Workflow.JobInfo

  @implement "implement"
  @not_run [nil, "skipped"]

  @typedoc "行を作らなかったジョブと、その理由"
  @type skipped :: %{required(String.t()) => String.t()}

  @doc "エージェントの実行の記録の行と、行を作らなかったジョブを返す"
  @spec build(WorkflowRun.t(), [Job.t()], [JobInfo.t()], [AgentReport.t()], [PullRequest.t()]) ::
          %{
            records: [Record.t()],
            skipped: [skipped()]
          }
  def build(%WorkflowRun{} = run, jobs, job_infos, reports, pulls) do
    results = Enum.map(job_infos, &build_one(&1, run, jobs, reports, pulls))

    %{
      records: for({:ok, record} <- results, do: record),
      skipped: for({:skipped, skipped} <- results, do: skipped)
    }
  end

  defp build_one(%JobInfo{} = info, run, jobs, reports, pulls) do
    with {:ok, job} <- find_job(jobs, info),
         {:ok, step} <- find_agent_step(job, info),
         {:ok, started_at, finished_at} <- times(step, job),
         :ok <- this_attempt(started_at, run) do
      report = Enum.find(reports, &(&1.job_type == info.job_type))
      pr_number = pr_number(info, pulls, started_at, job.completed_at || finished_at)
      timing = %{started_at: started_at, finished_at: finished_at}
      {:ok, record(info, run, job, step, report, pr_number, timing)}
    else
      {:skipped, reason} -> {:skipped, %{"job_type" => info.job_type, "reason" => reason}}
    end
  end

  defp record(info, run, job, step, report, pr_number, timing) do
    %{
      "schema" => Record.schema(),
      "issue_number" => info.issue_number,
      "pr_number" => pr_number,
      "run_id" => run.id,
      "run_attempt" => run.attempt,
      "job_type" => info.job_type,
      "result" => result(info, job, step, report, pr_number, timing),
      "turns" => report && report.turns,
      "cost_usd" => report && report.cost_usd,
      "model" => report && report.model,
      "started_at" => Input.format_time(timing.started_at),
      "finished_at" => Input.format_time(timing.finished_at)
    }
  end

  defp find_job(jobs, info) do
    case Enum.find(jobs, &(job_type(&1) == info.job_type)) do
      nil -> {:skipped, "ジョブがない"}
      job -> {:ok, job}
    end
  end

  defp job_type(%Job{name: name}), do: name |> String.split(" / ") |> List.last()

  defp find_agent_step(job, info) do
    case Enum.find(job.steps, &(&1.name == info.agent_step)) do
      nil -> {:skipped, "エージェントの step (#{info.agent_step}) がない"}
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

  defp this_attempt(started_at, %WorkflowRun{started_at: attempt_started_at}) do
    if DateTime.compare(started_at, attempt_started_at) == :lt,
      do: {:skipped, "前の試行から引き継いだジョブ"},
      else: :ok
  end

  defp pr_number(%JobInfo{pr_number: pr_number}, _pulls, _from, _to) when is_integer(pr_number),
    do: pr_number

  defp pr_number(%JobInfo{job_type: @implement, issue_number: issue}, pulls, from, to)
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

  defp pr_number(_info, _pulls, _from, _to), do: nil

  defp within?(time, from, to),
    do: DateTime.compare(time, from) != :lt and DateTime.compare(time, to) != :gt

  defp result(info, job, step, report, pr_number, timing) do
    subtype = report && report.subtype

    cond do
      subtype == "error_max_turns" -> "max_turns"
      subtype == "error_max_budget_usd" -> "max_budget"
      timed_out?(info, timing) -> "timeout"
      "cancelled" in [job.conclusion, step.conclusion] -> "cancelled"
      info.job_type == @implement -> implement_result(step, pr_number)
      job.conclusion == "success" -> "success"
      true -> "error"
    end
  end

  defp timed_out?(info, %{started_at: started_at, finished_at: finished_at}),
    do: DateTime.diff(finished_at, started_at) >= info.agent_timeout_minutes * 60

  defp implement_result(%{conclusion: "success"}, nil), do: "no_pr"
  defp implement_result(%{conclusion: "success"}, _pr_number), do: "success"
  defp implement_result(_step, _pr_number), do: "error"
end
