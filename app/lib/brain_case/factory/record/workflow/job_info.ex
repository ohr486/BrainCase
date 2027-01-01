defmodule BrainCase.Factory.Record.Workflow.JobInfo do
  @moduledoc """
  工場のワークフローが、エージェントを動かす前に書く、ジョブの情報 (`<実行の種類>.job_info.json`) の JSON を読み、構造体にする。

      {"job_type": "implement", "issue_number": 12, "pr_number": null,
       "agent_step": "Run the agent", "agent_timeout_minutes": 45}

  - `job_type`: エージェントの実行の種類 (`implement`、`fix`、`review`)。ジョブの名前の最後の区切りと同じにする。
    ファイルの名前の実行の種類と同じでなければならない (下)
  - `issue_number`、`pr_number`: 起動した Issue と PR の番号 (分からなければ null)。実装では、PR はまだないので null
    にする (PR の一覧から探す)
  - `agent_step`: エージェントを動かす step の名前。この step の結果と時刻で、実行の時刻と結果を決める
  - `agent_timeout_minutes`: その step の `timeout-minutes`。step がこの時間まで動いたら、時間の上限に当たったとする

  エージェントが動く前に書いて artifact に上げるので、エージェントは上げた中身を変えられない。エージェントが artifact を
  上げ直しても、記録では、artifact ができた時刻で見分けて使わない (`BrainCase.Factory.Record.AgentRun`)。

  エージェントの実行の記録 (`BrainCase.Factory.Record.AgentRun`) で、どのジョブを、どの step で記録するかを決めるのに使う。

  どの実行の種類のジョブの情報かは、呼ぶ側が、ファイルの名前 (`<実行の種類>.job_info.json`) から読んで渡す。記録の
  ワークフローは、ファイルを、同じ実行の種類の artifact (`artifact_name/2`) からだけ取り出す。中身の `job_type` が
  ファイルの名前と違えば、エラーにする。偽の artifact (たとえば、動かない修正のジョブの分) に、ほかの実行の種類の
  ジョブの情報を入れ、時刻の確かめを本物の artifact で通させないため。

  公開の API (ソフトウェアアーキテクチャの ADR の決まり3): 記録の Mix のタスク (`mix brain_case.factory.*`) から呼ぶ。
  """

  alias BrainCase.Factory.Record.Input

  @job_types ~w(implement fix review)

  @enforce_keys [:job_type, :issue_number, :pr_number, :agent_step, :agent_timeout_minutes]
  defstruct [:job_type, :issue_number, :pr_number, :agent_step, :agent_timeout_minutes]

  @type t :: %__MODULE__{
          job_type: String.t(),
          issue_number: pos_integer() | nil,
          pr_number: pos_integer() | nil,
          agent_step: String.t(),
          agent_timeout_minutes: pos_integer()
        }

  @doc """
  試行の番号 `attempt` の、実行の種類 `job_type` のジョブの情報を上げる artifact の名前を返す。

  工場のワークフロー (`factory.yml`、`factory-fix.yml`、`factory-review.yml` の「Upload the job info for the record」)
  と、記録のワークフロー (`factory-record.yml`) の名前と同じにする。
  """
  @spec artifact_name(pos_integer(), String.t()) :: String.t()
  def artifact_name(attempt, job_type), do: "factory-record-#{attempt}-#{job_type}-job-info"

  @doc "実行の種類 `job_type` (ファイルの名前から読んだもの) のジョブの情報の JSON を読み、構造体を返す"
  @spec parse(String.t(), String.t()) :: {:ok, t()} | {:error, String.t()}
  def parse(json, job_type) do
    what = "job_info"

    with :ok <- known_job_type(job_type),
         {:ok, info} <- Input.object(json, what),
         :ok <- same_job_type(info, job_type, what),
         {:ok, issue_number} <- Input.optional_pos_integer(info, "issue_number", what),
         {:ok, pr_number} <- Input.optional_pos_integer(info, "pr_number", what),
         {:ok, agent_step} <- Input.string(info, "agent_step", what),
         {:ok, timeout} <- Input.pos_integer(info, "agent_timeout_minutes", what) do
      {:ok,
       %__MODULE__{
         job_type: job_type,
         issue_number: issue_number,
         pr_number: pr_number,
         agent_step: agent_step,
         agent_timeout_minutes: timeout
       }}
    end
  end

  defp known_job_type(job_type) when job_type in @job_types, do: :ok

  defp known_job_type(job_type),
    do: {:error, "ファイルの名前の実行の種類が #{Enum.join(@job_types, "、")} のどれでもない (#{job_type})"}

  defp same_job_type(info, job_type, what) do
    case Input.string(info, "job_type", what) do
      {:ok, ^job_type} ->
        :ok

      {:ok, other} ->
        {:error, "#{what}.job_type がファイルの名前の実行の種類 (#{job_type}) と違う (#{other})"}

      error ->
        error
    end
  end
end
