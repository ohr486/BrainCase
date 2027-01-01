defmodule BrainCase.Factory.IssueChecklist.Event do
  @moduledoc """
  GitHub Actions の issues のイベント (GITHUB_EVENT_PATH の JSON) から、閉じた Issue の確かめ
  (`BrainCase.Factory.IssueChecklist`) に使うものを読み、構造体にする。

  使うのは `action`、`issue.state_reason`、`issue.body` だけ。外のデータを境界で一度だけ読み、
  判断の関数にはこの構造体を渡す (ソフトウェアアーキテクチャの ADR の決まり7。#103)。

  公開の API (同じ ADR の決まり3): 工場の機能 (`BrainCase.Factory`) の外にある、
  工場の Mix のタスク (`mix brain_case.factory.*`) から呼ぶ。
  """

  @enforce_keys [:action, :state_reason, :body]
  defstruct [:action, :state_reason, :body]

  @typedoc """
  - action: イベントの種類 (closed など)
  - state_reason: Issue を閉じた理由 (completed、not_planned など。開いている Issue では nil)
  - body: Issue の本文 (誰でも書ける外からの入力。null なら nil)
  """
  @type t :: %__MODULE__{
          action: String.t(),
          state_reason: String.t() | nil,
          body: String.t() | nil
        }

  @doc "イベントの JSON を読み、構造体を返す"
  @spec parse(String.t()) :: {:ok, t()} | {:error, String.t()}
  def parse(json) do
    with {:ok, event} <- decode(json),
         {:ok, action} <- fetch_action(event),
         {:ok, issue} <- fetch_issue(event),
         {:ok, state_reason} <- fetch_state_reason(issue),
         {:ok, body} <- fetch_body(issue) do
      {:ok, %__MODULE__{action: action, state_reason: state_reason, body: body}}
    end
  end

  defp decode(json) do
    case JSON.decode(json) do
      {:ok, event} when is_map(event) -> {:ok, event}
      {:ok, _other} -> {:error, "イベントが JSON のオブジェクトではない"}
      {:error, reason} -> {:error, "イベントが JSON として読めない (#{inspect(reason)})"}
    end
  end

  defp fetch_action(%{"action" => action}) when is_binary(action), do: {:ok, action}
  defp fetch_action(_event), do: {:error, "イベントの action が文字列ではない"}

  defp fetch_issue(%{"issue" => issue}) when is_map(issue), do: {:ok, issue}
  defp fetch_issue(_event), do: {:error, "イベントに issue がない (issues のイベントではない)"}

  # 閉じていない Issue では、state_reason がないか null
  defp fetch_state_reason(issue) do
    case Map.get(issue, "state_reason") do
      reason when is_binary(reason) or is_nil(reason) -> {:ok, reason}
      _other -> {:error, "issue.state_reason が文字列でも null でもない"}
    end
  end

  defp fetch_body(%{"body" => body}) when is_binary(body) or is_nil(body), do: {:ok, body}
  defp fetch_body(_issue), do: {:error, "issue.body が文字列でも null でもない"}
end
