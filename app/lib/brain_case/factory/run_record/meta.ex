defmodule BrainCase.Factory.RunRecord.Meta do
  @moduledoc """
  工場のワークフローが、エージェントを動かす前に書く、ジョブの情報の JSON を読み、構造体にする。

      {"job_type": "implement", "issue_number": 12, "pr_number": null,
       "agent_step": "Run the agent", "agent_timeout_minutes": 45}

  - `job_type`: エージェントの実行の種類 (`implement`、`fix`、`review`)。ジョブの名前の最後の区切りと同じにする
  - `issue_number`、`pr_number`: 起動した Issue と PR の番号 (分からなければ null)。実装では、PR はまだないので null
    にする (PR の一覧から探す)
  - `agent_step`: エージェントを動かす step の名前。この step の結果と時刻で、実行の時刻と結果を決める
  - `agent_timeout_minutes`: その step の `timeout-minutes`。step がこの時間まで動いたら、時間の上限に当たったとする

  エージェントが動く前に書くので、エージェントは中身を変えられない。

  公開の API (ソフトウェアアーキテクチャの ADR の決まり3): 工場の Mix のタスク (`mix brain_case.factory.*`) から呼ぶ。
  """

  alias BrainCase.Factory.RecordInput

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

  @doc "ジョブの情報の JSON を読み、構造体を返す"
  @spec parse(String.t()) :: {:ok, t()} | {:error, String.t()}
  def parse(json) do
    what = "meta"

    with {:ok, meta} <- RecordInput.object(json, what),
         {:ok, job_type} <- job_type(meta, what),
         {:ok, issue_number} <- RecordInput.optional_pos_integer(meta, "issue_number", what),
         {:ok, pr_number} <- RecordInput.optional_pos_integer(meta, "pr_number", what),
         {:ok, agent_step} <- RecordInput.string(meta, "agent_step", what),
         {:ok, timeout} <- RecordInput.pos_integer(meta, "agent_timeout_minutes", what) do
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

  defp job_type(meta, what) do
    case RecordInput.string(meta, "job_type", what) do
      {:ok, job_type} when job_type in @job_types ->
        {:ok, job_type}

      {:ok, other} ->
        {:error, "#{what}.job_type が #{Enum.join(@job_types, "、")} のどれでもない (#{other})"}

      error ->
        error
    end
  end
end
