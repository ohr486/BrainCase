defmodule BrainCase.Factory.Record.GitHub.Artifact do
  @moduledoc """
  ワークフローの実行の artifact の一覧 (REST API の `GET /repos/{owner}/{repo}/actions/runs/{run_id}/artifacts` の
  JSON。全部のページの `artifacts` を1つにまとめたもの) を読み、構造体にする。

  artifact の名前とできた時刻は GitHub が付ける。エージェントが artifact を上げ直すと (消して作り直すと)、できた時刻は
  新しくなる。記録では、ジョブの情報の artifact が、ジョブが始まってからエージェントの step が始まるまでにできたかを
  見るのに使う (`BrainCase.Factory.Record.AgentRun`)。

  公開の API (ソフトウェアアーキテクチャの ADR の決まり3): 記録の Mix のタスク (`mix brain_case.factory.*`) から呼ぶ。
  """

  alias BrainCase.Factory.Record.Input

  @enforce_keys [:name, :created_at]
  defstruct [:name, :created_at]

  @typedoc """
  - name: artifact の名前
  - created_at: artifact ができた時刻
  """
  @type t :: %__MODULE__{name: String.t(), created_at: DateTime.t()}

  @doc "artifact の一覧の JSON (`{\"artifacts\": [...]}`) を読み、構造体のリストを返す"
  @spec parse_list(String.t()) :: {:ok, [t()]} | {:error, String.t()}
  def parse_list(json) do
    with {:ok, body} <- Input.object(json, "artifacts"),
         {:ok, artifacts} <- Input.objects(body["artifacts"], "artifacts.artifacts") do
      Input.map_all(artifacts, "artifacts", &parse_artifact/2)
    end
  end

  defp parse_artifact(artifact, what) do
    with {:ok, name} <- Input.string(artifact, "name", what),
         {:ok, created_at} <- Input.time(artifact, "created_at", what) do
      {:ok, %__MODULE__{name: name, created_at: created_at}}
    end
  end
end
