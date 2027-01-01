defmodule BrainCase.Factory.RunRecord.Job do
  @moduledoc """
  工場のワークフローの実行のジョブの一覧 (REST API の
  `GET /repos/{owner}/{repo}/actions/runs/{run_id}/attempts/{attempt_number}/jobs` の JSON) を読み、構造体にする。

  ジョブの種類 (`job_type`) は、ジョブの名前の最後の区切り (` / ` の後) から読む。呼び出したワークフロー
  (`workflow_call`) のジョブは、`review / review` のように、呼んだ側のジョブの名前が前に付くため。

  ジョブと step の結果と時刻は GitHub が付けるので、工場のエージェントは書き換えられない。

  公開の API (ソフトウェアアーキテクチャの ADR の決まり3): 工場の Mix のタスク (`mix brain_case.factory.*`) から呼ぶ。
  """

  alias BrainCase.Factory.RecordInput

  @enforce_keys [:name, :job_type, :conclusion, :completed_at, :steps]
  defstruct [:name, :job_type, :conclusion, :completed_at, :steps]

  @typedoc """
  ジョブの step。conclusion は GitHub の結果 (`success`、`failure`、`cancelled`、`skipped` など。まだなら nil)
  """
  @type step :: %{
          name: String.t(),
          conclusion: String.t() | nil,
          started_at: DateTime.t() | nil,
          completed_at: DateTime.t() | nil
        }

  @typedoc """
  - name: ジョブの名前
  - job_type: ジョブの名前の最後の区切り (`implement`、`fix`、`review` など)
  - conclusion: ジョブの結果 (まだなら nil)
  - completed_at: ジョブが終わった時刻 (まだなら nil)
  - steps: step の一覧
  """
  @type t :: %__MODULE__{
          name: String.t(),
          job_type: String.t(),
          conclusion: String.t() | nil,
          completed_at: DateTime.t() | nil,
          steps: [step()]
        }

  @doc "ジョブの一覧の JSON (`{\"jobs\": [...]}`) を読み、構造体のリストを返す"
  @spec parse_list(String.t()) :: {:ok, [t()]} | {:error, String.t()}
  def parse_list(json) do
    with {:ok, body} <- RecordInput.object(json, "jobs"),
         {:ok, jobs} <- RecordInput.objects(body["jobs"], "jobs.jobs") do
      RecordInput.map_all(jobs, "jobs", &parse_job/2)
    end
  end

  defp parse_job(job, what) do
    with {:ok, name} <- RecordInput.string(job, "name", what),
         {:ok, conclusion} <- RecordInput.optional_string(job, "conclusion", what),
         {:ok, completed_at} <- RecordInput.optional_time(job, "completed_at", what),
         {:ok, steps} <- RecordInput.objects(Map.get(job, "steps", []), "#{what}.steps"),
         {:ok, steps} <- RecordInput.map_all(steps, "#{what}.steps", &parse_step/2) do
      {:ok,
       %__MODULE__{
         name: name,
         job_type: name |> String.split(" / ") |> List.last(),
         conclusion: conclusion,
         completed_at: completed_at,
         steps: steps
       }}
    end
  end

  defp parse_step(step, what) do
    with {:ok, name} <- RecordInput.string(step, "name", what),
         {:ok, conclusion} <- RecordInput.optional_string(step, "conclusion", what),
         {:ok, started_at} <- RecordInput.optional_time(step, "started_at", what),
         {:ok, completed_at} <- RecordInput.optional_time(step, "completed_at", what) do
      {:ok,
       %{name: name, conclusion: conclusion, started_at: started_at, completed_at: completed_at}}
    end
  end
end
