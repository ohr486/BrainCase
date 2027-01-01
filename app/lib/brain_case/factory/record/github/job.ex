defmodule BrainCase.Factory.Record.GitHub.Job do
  @moduledoc """
  ワークフローの実行の試行のジョブの一覧 (REST API の
  `GET /repos/{owner}/{repo}/actions/runs/{run_id}/attempts/{attempt_number}/jobs` の JSON) を読み、構造体にする。

  ジョブと step の結果と時刻は GitHub が付けるので、工場のエージェントは書き換えられない。

  公開の API (ソフトウェアアーキテクチャの ADR の決まり3): 記録の Mix のタスク (`mix brain_case.factory.*`) から呼ぶ。
  """

  alias BrainCase.Factory.Record.GitHub.Step
  alias BrainCase.Factory.Record.Input

  @enforce_keys [:name, :conclusion, :started_at, :completed_at, :steps]
  defstruct [:name, :conclusion, :started_at, :completed_at, :steps]

  @typedoc """
  - name: ジョブの名前。呼び出したワークフロー (`workflow_call`) のジョブは、`review / review` のように、
    呼んだ側のジョブの名前が前に付く
  - conclusion: ジョブの結果 (`success`、`failure`、`cancelled`、`skipped` など。まだなら nil)
  - started_at: ジョブが始まった時刻 (まだなら nil)
  - completed_at: ジョブが終わった時刻 (まだなら nil)
  - steps: step の一覧
  """
  @type t :: %__MODULE__{
          name: String.t(),
          conclusion: String.t() | nil,
          started_at: DateTime.t() | nil,
          completed_at: DateTime.t() | nil,
          steps: [Step.t()]
        }

  @doc "ジョブの一覧の JSON (`{\"jobs\": [...]}`) を読み、構造体のリストを返す"
  @spec parse_list(String.t()) :: {:ok, [t()]} | {:error, String.t()}
  def parse_list(json) do
    with {:ok, body} <- Input.object(json, "jobs"),
         {:ok, jobs} <- Input.objects(body["jobs"], "jobs.jobs") do
      Input.map_all(jobs, "jobs", &parse_job/2)
    end
  end

  defp parse_job(job, what) do
    with {:ok, name} <- Input.string(job, "name", what),
         {:ok, conclusion} <- Input.optional_string(job, "conclusion", what),
         {:ok, started_at} <- Input.optional_time(job, "started_at", what),
         {:ok, completed_at} <- Input.optional_time(job, "completed_at", what),
         {:ok, steps} <- Input.objects(Map.get(job, "steps", []), "#{what}.steps"),
         {:ok, steps} <- Input.map_all(steps, "#{what}.steps", &Step.parse/2) do
      {:ok,
       %__MODULE__{
         name: name,
         conclusion: conclusion,
         started_at: started_at,
         completed_at: completed_at,
         steps: steps
       }}
    end
  end
end
