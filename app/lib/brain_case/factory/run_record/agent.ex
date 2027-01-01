defmodule BrainCase.Factory.RunRecord.Agent do
  @moduledoc """
  工場のワークフローが、エージェントを動かした後に、エージェントの実行の結果のファイル (`execution_file`) から
  取り出して書く JSON を読み、構造体にする。

      {"job_type": "implement", "subtype": "success", "num_turns": 17,
       "total_cost_usd": 0.57, "model": "claude-opus-5-5"}

  - `subtype`: 実行の終わり方 (Claude Code の結果のメッセージの `subtype`。`success`、`error_max_turns`、
    `error_max_budget_usd`、`error_during_execution` など)
  - `num_turns`、`total_cost_usd`、`model`: ターン数、見積もりの額、モデル

  どの値も、分からなければ null にする。これらはエージェントのジョブの中にしかない、エージェントの申告の値である。
  エージェントは裏でプロセスを残せるので、わざと書き換えればごまかせる (工場の判断の ADR の守りの決まり1と同じ理由)。
  昇格の判断に使う値 (人の介入、マージ) には使わない (templates/brain/README.md の「工場の実行の記録」)。

  公開の API (ソフトウェアアーキテクチャの ADR の決まり3): 工場の Mix のタスク (`mix brain_case.factory.*`) から呼ぶ。
  """

  alias BrainCase.Factory.RecordInput

  @enforce_keys [:job_type, :subtype, :turns, :cost_usd, :model]
  defstruct [:job_type, :subtype, :turns, :cost_usd, :model]

  @type t :: %__MODULE__{
          job_type: String.t(),
          subtype: String.t() | nil,
          turns: non_neg_integer() | nil,
          cost_usd: number() | nil,
          model: String.t() | nil
        }

  @doc "エージェントの申告の値の JSON を読み、構造体を返す"
  @spec parse(String.t()) :: {:ok, t()} | {:error, String.t()}
  def parse(json) do
    what = "agent"

    with {:ok, agent} <- RecordInput.object(json, what),
         {:ok, job_type} <- RecordInput.string(agent, "job_type", what),
         {:ok, subtype} <- RecordInput.optional_string(agent, "subtype", what),
         {:ok, turns} <- RecordInput.optional_non_neg_integer(agent, "num_turns", what),
         {:ok, cost_usd} <- RecordInput.optional_number(agent, "total_cost_usd", what),
         {:ok, model} <- RecordInput.optional_string(agent, "model", what) do
      {:ok,
       %__MODULE__{
         job_type: job_type,
         subtype: subtype,
         turns: turns,
         cost_usd: cost_usd,
         model: model
       }}
    end
  end
end
