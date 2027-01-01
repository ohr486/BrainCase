defmodule Mix.Tasks.BrainCase.Factory.RecordRuns do
  @shortdoc "工場のワークフローの実行の1回の試行から、エージェントの実行の記録の行を作る"

  @moduledoc """
  工場のワークフローの実行の1回の試行から、エージェントの実行の記録 (`runs`) の行を作る (BrainCase.Factory.RunRecord)。

      mix brain_case.factory.record_runs --run run.json --jobs jobs.json --pulls pulls.json \\
        --meta-dir meta --output records.json

  - `--run`: ワークフローの実行の試行 (REST API の `GET .../actions/runs/{run_id}/attempts/{attempt_number}`)
  - `--jobs`: その試行のジョブの一覧 (`GET .../actions/runs/{run_id}/attempts/{attempt_number}/jobs`)
  - `--pulls`: PR の一覧 (`GET .../pulls?state=all`。実装でできた PR を探す)
  - `--meta-dir`: 工場のワークフローが書いたファイルのディレクトリ。エージェントを動かす前に書くジョブの情報
    (`*.meta.json`。BrainCase.Factory.RunRecord.Meta) と、動かした後に書くエージェントの申告の値
    (`<実行の種類>.agent.json`。BrainCase.Factory.RunRecord.Agent。実行の種類はファイルの名前から読み、中身からは読まない)

  結果を `--output` の JSON に書く。記録のファイルに書き足すのは `mix brain_case.factory.append_records` がする。

      {"status": "ok", "records": [記録の行, ...], "skipped": [{"job_type": "...", "reason": "..."}, ...],
       "ignored": [{"file": "...", "reason": "..."}, ...]}

  ファイルが読めないか、形が違うときは失敗で終わる。ただし、エージェントの申告の値 (`*.agent.json`) の形が
  違うときは、その申告はなかったことにし (記録の値は null)、`ignored` にファイルと理由を書いて続ける。
  申告はエージェントが書き換えられるので、壊されても、同じ実行のほかの記録 (GitHub の値から作るもの) を残すため。
  """

  use Mix.Task

  alias BrainCase.Factory.IssueEventTask
  alias BrainCase.Factory.RunRecord
  alias BrainCase.Factory.RunRecord.Agent
  alias BrainCase.Factory.RunRecord.Job
  alias BrainCase.Factory.RunRecord.Meta
  alias BrainCase.Factory.RunRecord.Pull
  alias BrainCase.Factory.RunRecord.Run

  @switches [run: :string, jobs: :string, pulls: :string, meta_dir: :string, output: :string]
  @required [:run, :jobs, :pulls, :meta_dir, :output]
  @usage "mix brain_case.factory.record_runs --run <実行の JSON> --jobs <ジョブの JSON> " <>
           "--pulls <PR の一覧の JSON> --meta-dir <ジョブの情報のディレクトリ> --output <結果の JSON>"

  @impl Mix.Task
  def run(args) do
    opts = IssueEventTask.parse_args!(args, @switches, @usage, @required)

    run = read!(opts[:run], &Run.parse/1)
    jobs = read!(opts[:jobs], &Job.parse_list/1)
    pulls = read!(opts[:pulls], &Pull.parse_list/1)
    metas = read_dir!(opts[:meta_dir], "*.meta.json", &Meta.parse/1)
    {agents, ignored} = read_agents!(opts[:meta_dir])

    %{records: records, skipped: skipped} = RunRecord.build(run, jobs, metas, agents, pulls)

    IssueEventTask.write_result!(
      opts[:output],
      %{"status" => "ok", "records" => records, "skipped" => skipped, "ignored" => ignored},
      "record runs"
    )
  end

  defp read!(path, parse), do: path |> IssueEventTask.read_file!() |> parse.() |> ok!(path)

  defp read_dir!(dir, pattern, parse), do: dir |> files!(pattern) |> Enum.map(&read!(&1, parse))

  defp read_agents!(dir) do
    results =
      for path <- files!(dir, "*.agent.json") do
        {path,
         path |> IssueEventTask.read_file!() |> Agent.parse(Path.basename(path, ".agent.json"))}
      end

    {
      for({_path, {:ok, agent}} <- results, do: agent),
      for(
        {path, {:error, reason}} <- results,
        do: %{"file" => Path.basename(path), "reason" => reason}
      )
    }
  end

  defp files!(dir, pattern) do
    unless File.dir?(dir), do: Mix.raise("#{dir}: ディレクトリがない")

    dir |> Path.join(pattern) |> Path.wildcard() |> Enum.sort()
  end

  defp ok!({:ok, value}, _path), do: value
  defp ok!({:error, message}, path), do: Mix.raise("#{path}: #{message}")
end
