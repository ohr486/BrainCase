defmodule BrainCase.Factory.LinkedIssue.PullRequest do
  @moduledoc """
  PR が閉じたときの pull_request のイベント (GITHUB_EVENT_PATH の JSON) から、PR とつなぐ Issue を決めること
  (`BrainCase.Factory.LinkedIssue`) に使うものを読み、構造体にする (#203)。

  使うのは `pull_request.user.login`、`pull_request.head.ref`、`pull_request.body` だけ。外のデータを境界で一度だけ読み、
  判断の関数にはこの構造体を渡す (ソフトウェアアーキテクチャの ADR の決まり7)。

  公開の API (同じ ADR の決まり3): 工場の機能 (`BrainCase.Factory`) の外にある、
  工場の Mix のタスク (`mix brain_case.factory.link_issue`) から呼ぶ。
  """

  @enforce_keys [:author, :head_ref, :body]
  defstruct @enforce_keys

  @typedoc """
  - author: PR を作ったアカウント (`user.login`)
  - head_ref: PR のブランチの名前
  - body: PR の本文 (null なら nil)
  """
  @type t :: %__MODULE__{author: String.t(), head_ref: String.t(), body: String.t() | nil}

  @doc "PR のイベントの JSON を読み、構造体を返す"
  @spec parse(String.t()) :: {:ok, t()} | {:error, String.t()}
  def parse(json) do
    with {:ok, event} <- decode(json),
         {:ok, pull} <- fetch_pull_request(event),
         {:ok, author} <- fetch_author(pull),
         {:ok, head_ref} <- fetch_head_ref(pull),
         {:ok, body} <- fetch_body(pull) do
      {:ok, %__MODULE__{author: author, head_ref: head_ref, body: body}}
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

  defp fetch_author(%{"user" => %{"login" => login}}) when is_binary(login), do: {:ok, login}
  defp fetch_author(_pull), do: {:error, "pull_request.user.login が文字列ではない"}

  defp fetch_head_ref(%{"head" => %{"ref" => ref}}) when is_binary(ref), do: {:ok, ref}
  defp fetch_head_ref(_pull), do: {:error, "pull_request.head.ref が文字列ではない"}

  defp fetch_body(%{"body" => body}) when is_binary(body) or is_nil(body), do: {:ok, body}
  defp fetch_body(_pull), do: {:error, "pull_request.body が文字列でも null でもない"}
end
