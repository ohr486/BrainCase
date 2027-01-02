defmodule BrainCase.Factory.ChecklistFill.Issue do
  @moduledoc """
  工場の PR か人の PR とつないだ Issue (REST API の JSON) から、チェックボックスを埋めること
  (`BrainCase.Factory.ChecklistFill`) に使うもの (本文と、番号が PR のものか (`pull_request` のキーがあるか)) を読み、
  構造体にする。

  外のデータを境界で一度だけ読み、判断の関数にはこの構造体を渡す (ソフトウェアアーキテクチャの ADR の決まり7。#103)。

  公開の API (同じ ADR の決まり3): 工場の機能 (`BrainCase.Factory`) の外にある、
  工場の Mix のタスク (`mix brain_case.factory.*`) から呼ぶ。
  """

  @enforce_keys [:body]
  defstruct [:body, pull_request: false]

  @typedoc """
  - body: Issue の本文 (null なら nil)
  - pull_request: 番号が PR のものか (Issue の API は PR も返し、そのときは `pull_request` のキーがある)
  """
  @type t :: %__MODULE__{body: String.t() | nil, pull_request: boolean()}

  @doc "Issue の JSON を読み、構造体を返す"
  @spec parse(String.t()) :: {:ok, t()} | {:error, String.t()}
  def parse(json) do
    case JSON.decode(json) do
      {:ok, %{"body" => body} = issue} when is_binary(body) or is_nil(body) ->
        {:ok, %__MODULE__{body: body, pull_request: Map.has_key?(issue, "pull_request")}}

      {:ok, value} when is_map(value) ->
        {:error, "issue.body が文字列でも null でもない"}

      {:ok, _other} ->
        {:error, "Issue が JSON のオブジェクトではない"}

      {:error, reason} ->
        {:error, "Issue が JSON として読めない (#{inspect(reason)})"}
    end
  end
end
