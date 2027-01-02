defmodule BrainCase.Factory.ChecklistFill.PullRequest do
  @moduledoc """
  工場の PR と人の PR が閉じたときの pull_request のイベント (GITHUB_EVENT_PATH の JSON) から、
  チェックボックスを埋めること (`BrainCase.Factory.ChecklistFill`) に使うものを読み、構造体にする。

  使うのは `pull_request.number`、`pull_request.body`、`pull_request.merged` だけ。外のデータを境界で一度だけ読み、
  判断の関数にはこの構造体を渡す (ソフトウェアアーキテクチャの ADR の決まり7。#103)。

  公開の API (同じ ADR の決まり3): 工場の機能 (`BrainCase.Factory`) の外にある、
  工場の Mix のタスク (`mix brain_case.factory.*`) から呼ぶ。
  """

  @enforce_keys [:number, :body, :merged]
  defstruct [:number, :body, :merged]

  @typedoc """
  - number: PR の番号
  - body: PR の本文 (工場の PR はエージェント、人の PR は人か手元のエージェントが書いたもの。null なら nil)
  - merged: マージされたか (`merged` が true のときだけ true)
  """
  @type t :: %__MODULE__{
          number: pos_integer(),
          body: String.t() | nil,
          merged: boolean()
        }

  @doc "PR のイベントの JSON を読み、構造体を返す"
  @spec parse(String.t()) :: {:ok, t()} | {:error, String.t()}
  def parse(json) do
    with {:ok, event} <- decode(json),
         {:ok, pull} <- fetch_pull_request(event),
         {:ok, number} <- fetch_number(pull),
         {:ok, body} <- fetch_body(pull) do
      {:ok, %__MODULE__{number: number, body: body, merged: pull["merged"] == true}}
    end
  end

  defp decode(json) do
    case JSON.decode(json) do
      {:ok, value} when is_map(value) -> {:ok, value}
      {:ok, _other} -> {:error, "PR のイベントが JSON のオブジェクトではない"}
      {:error, reason} -> {:error, "PR のイベントが JSON として読めない (#{inspect(reason)})"}
    end
  end

  defp fetch_pull_request(%{"pull_request" => pull}) when is_map(pull), do: {:ok, pull}

  defp fetch_pull_request(_event),
    do: {:error, "イベントに pull_request がない (pull_request のイベントではない)"}

  defp fetch_number(%{"number" => number}) when is_integer(number) and number > 0,
    do: {:ok, number}

  defp fetch_number(_pull), do: {:error, "pull_request.number が正の整数ではない"}

  defp fetch_body(%{"body" => body}) when is_binary(body) or is_nil(body), do: {:ok, body}
  defp fetch_body(_pull), do: {:error, "pull_request.body が文字列でも null でもない"}
end
