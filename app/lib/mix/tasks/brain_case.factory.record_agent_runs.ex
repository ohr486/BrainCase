defmodule Mix.Tasks.BrainCase.Factory.RecordAgentRuns do
  @shortdoc "工場のワークフローの実行の1回の試行から、エージェントの実行の記録の行を作る"

  @moduledoc """
  工場のワークフローの実行の1回の試行から、エージェントの実行の記録 (`agent_runs`) の行を作る
  (BrainCase.Factory.Record.AgentRun)。記録の全体の流れは BrainCase.Factory.Record にある。

      mix brain_case.factory.record_agent_runs --run run.json --jobs jobs.json --pulls pulls.json \\
        --artifacts artifacts.json --workflow-dir workflow --output records.json

  - `--run`: ワークフローの実行の試行 (REST API の `GET .../actions/runs/{run_id}/attempts/{attempt_number}`)
  - `--jobs`: その試行のジョブの一覧 (`GET .../actions/runs/{run_id}/attempts/{attempt_number}/jobs`)
  - `--pulls`: PR の一覧 (`GET .../pulls?state=all`。実装でできた PR を探す)
  - `--artifacts`: その実行の artifact の一覧 (`GET .../actions/runs/{run_id}/artifacts` の `artifacts` を全部のページで
    まとめ、`{"artifacts": [...]}` にしたもの。ジョブの情報の artifact ができた時刻を確かめる)
  - `--workflow-dir`: 工場のワークフローが書いたファイルのディレクトリ。エージェントを動かす前に書くジョブの情報
    (`<実行の種類>.job_info.json`。BrainCase.Factory.Record.Workflow.JobInfo) と、動かした後に書くエージェントの申告
    (`<実行の種類>.agent_report.json`。BrainCase.Factory.Record.Workflow.AgentReport。実行の種類はファイルの名前から
    読み、中身からは読まない)

  結果を `--output` の JSON に書く。記録のファイルに書き足すのは `mix brain_case.factory.append_records` がする。

      {"status": "ok", "records": [記録の行, ...], "skipped": [{"job_type": "...", "reason": "..."}, ...],
       "ignored": [{"file": "...", "reason": "..."}, ...]}

  ファイルが読めないか、形が違うときは失敗で終わる。ただし、ワークフローが artifact から取り出したファイル (ジョブの
  情報と申告) の形が違うときは、そのファイルは使わず、`ignored` にファイルと理由を書いて続ける。申告はなかったことに
  し (記録の値は null)、ジョブの情報が使えないジョブは記録しない。どちらのファイルも、エージェントが artifact を
  上げられれば (#153) 偽物を置けるので、壊されても、同じ実行のほかの記録を残すため。
  どちらのファイルも、実行の種類はファイルの名前から読み、中身からは読まない。
  """

  use Mix.Task

  alias BrainCase.Factory.IssueEventTask
  alias BrainCase.Factory.Record.AgentRun
  alias BrainCase.Factory.Record.GitHub.Artifact
  alias BrainCase.Factory.Record.GitHub.Job
  alias BrainCase.Factory.Record.GitHub.PullRequest
  alias BrainCase.Factory.Record.GitHub.WorkflowRun
  alias BrainCase.Factory.Record.Workflow.AgentReport
  alias BrainCase.Factory.Record.Workflow.JobInfo

  @job_info ".job_info.json"
  @agent_report ".agent_report.json"

  @switches [
    run: :string,
    jobs: :string,
    pulls: :string,
    artifacts: :string,
    workflow_dir: :string,
    output: :string
  ]
  @required [:run, :jobs, :pulls, :artifacts, :workflow_dir, :output]
  @usage "mix brain_case.factory.record_agent_runs --run <実行の試行の JSON> --jobs <ジョブの JSON> " <>
           "--pulls <PR の一覧の JSON> --artifacts <artifact の一覧の JSON> " <>
           "--workflow-dir <ワークフローが書いたファイルのディレクトリ> --output <結果の JSON>"

  @impl Mix.Task
  def run(args) do
    opts = IssueEventTask.parse_args!(args, @switches, @usage, @required)

    run = read!(opts[:run], &WorkflowRun.parse/1)
    jobs = read!(opts[:jobs], &Job.parse_list/1)
    pulls = read!(opts[:pulls], &PullRequest.parse_list/1)
    artifacts = read!(opts[:artifacts], &Artifact.parse_list/1)

    {job_infos, ignored_infos} =
      read_workflow_files!(opts[:workflow_dir], @job_info, &JobInfo.parse/2)

    {reports, ignored_reports} =
      read_workflow_files!(opts[:workflow_dir], @agent_report, &AgentReport.parse/2)

    ignored = ignored_infos ++ ignored_reports

    %{records: records, skipped: skipped} =
      AgentRun.build(run, jobs, job_infos, reports, pulls, artifacts)

    IssueEventTask.write_result!(
      opts[:output],
      %{"status" => "ok", "records" => records, "skipped" => skipped, "ignored" => ignored},
      "record agent runs"
    )
  end

  defp read!(path, parse) do
    case path |> IssueEventTask.read_file!() |> parse.() do
      {:ok, value} -> value
      {:error, message} -> Mix.raise("#{path}: #{message}")
    end
  end

  # ワークフローが書いたファイルを読む。実行の種類はファイルの名前から読んで渡す。形の違うものは、止めずに理由を返す
  defp read_workflow_files!(dir, suffix, parse) do
    results =
      for path <- files!(dir, suffix) do
        job_type = Path.basename(path, suffix)
        {path, path |> IssueEventTask.read_file!() |> parse.(job_type)}
      end

    {
      for({_path, {:ok, value}} <- results, do: value),
      for(
        {path, {:error, reason}} <- results,
        do: %{"file" => Path.basename(path), "reason" => reason}
      )
    }
  end

  defp files!(dir, suffix) do
    unless File.dir?(dir), do: Mix.raise("#{dir}: ディレクトリがない")

    dir |> Path.join("*" <> suffix) |> Path.wildcard() |> Enum.sort()
  end
end
