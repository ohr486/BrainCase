defmodule BrainCase.Factory.RunRecord.Run do
  @moduledoc """
  工場のワークフローの実行の試行 (REST API の `GET /repos/{owner}/{repo}/actions/runs/{run_id}/attempts/{attempt_number}`
  の JSON) から、エージェントの実行の記録 (`BrainCase.Factory.RunRecord`) に使うもの (実行の ID、試行の番号、
  試行が始まった時刻) を読み、構造体にする。

  試行が始まった時刻は、前の試行から引き継いだジョブを見分けるのに使う。失敗したジョブだけを動かし直すと、
  新しい試行のジョブの一覧には、動かし直していないジョブも入る (ジョブの ID は新しくなるが、時刻は前の試行のまま)。

  公開の API (ソフトウェアアーキテクチャの ADR の決まり3): 工場の Mix のタスク (`mix brain_case.factory.*`) から呼ぶ。
  """

  alias BrainCase.Factory.RecordInput

  @enforce_keys [:id, :attempt, :started_at]
  defstruct [:id, :attempt, :started_at]

  @typedoc """
  id: 実行の ID (`github.run_id`)。attempt: 試行の番号 (`github.run_attempt`)。
  started_at: 試行が始まった時刻 (`run_started_at`)
  """
  @type t :: %__MODULE__{id: pos_integer(), attempt: pos_integer(), started_at: DateTime.t()}

  @doc "ワークフローの実行の試行の JSON を読み、構造体を返す"
  @spec parse(String.t()) :: {:ok, t()} | {:error, String.t()}
  def parse(json) do
    with {:ok, run} <- RecordInput.object(json, "run"),
         {:ok, id} <- RecordInput.pos_integer(run, "id", "run"),
         {:ok, attempt} <- RecordInput.pos_integer(run, "run_attempt", "run"),
         {:ok, started_at} <- RecordInput.time(run, "run_started_at", "run") do
      {:ok, %__MODULE__{id: id, attempt: attempt, started_at: started_at}}
    end
  end
end
