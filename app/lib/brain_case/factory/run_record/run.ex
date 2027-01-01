defmodule BrainCase.Factory.RunRecord.Run do
  @moduledoc """
  工場のワークフローの実行 (REST API の `GET /repos/{owner}/{repo}/actions/runs/{run_id}` の JSON) から、
  エージェントの実行の記録 (`BrainCase.Factory.RunRecord`) に使うもの (実行の ID と試行の番号) を読み、構造体にする。

  公開の API (ソフトウェアアーキテクチャの ADR の決まり3): 工場の Mix のタスク (`mix brain_case.factory.*`) から呼ぶ。
  """

  alias BrainCase.Factory.RecordInput

  @enforce_keys [:id, :attempt]
  defstruct [:id, :attempt]

  @typedoc "id: 実行の ID (`github.run_id`)。attempt: 試行の番号 (`github.run_attempt`)"
  @type t :: %__MODULE__{id: pos_integer(), attempt: pos_integer()}

  @doc "ワークフローの実行の JSON を読み、構造体を返す"
  @spec parse(String.t()) :: {:ok, t()} | {:error, String.t()}
  def parse(json) do
    with {:ok, run} <- RecordInput.object(json, "run"),
         {:ok, id} <- RecordInput.pos_integer(run, "id", "run"),
         {:ok, attempt} <- RecordInput.pos_integer(run, "run_attempt", "run") do
      {:ok, %__MODULE__{id: id, attempt: attempt}}
    end
  end
end
