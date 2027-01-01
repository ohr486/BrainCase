defmodule BrainCase.Factory.Usage.GitHub.ReviewComment do
  @moduledoc """
  PR の行へのコメント (REST API の `GET /repos/{owner}/{repo}/pulls/comments` の JSON の配列) を読み、構造体にする。
  本文は読まない。

  利用状況 (`BrainCase.Factory.Usage`) で、`review_comment_created` に使う。

  公開の API (ソフトウェアアーキテクチャの ADR の決まり3): 利用状況の Mix のタスク (`mix brain_case.factory.record_usage`)
  から呼ぶ。
  """

  alias BrainCase.Factory.Record.Input
  alias BrainCase.Factory.Usage.GitHub.Actor
  alias BrainCase.Factory.Usage.GitHub.Comment

  @pull_url ~r{/pulls/(\d+)$}

  @enforce_keys [:id, :author, :number, :at]
  defstruct @enforce_keys

  @typedoc "id: コメントの id。author: 書いたアカウント (分からなければ nil)。number: PR の番号。at: 書いた時刻"
  @type t :: %__MODULE__{
          id: pos_integer(),
          author: Actor.t() | nil,
          number: pos_integer(),
          at: DateTime.t()
        }

  @doc "行へのコメントの JSON を読み、構造体のリストを返す"
  @spec parse_list(String.t()) :: Input.result([t()])
  def parse_list(json) do
    with {:ok, comments} <- Input.list(json, "review_comments") do
      Input.map_all(comments, "review_comments", &parse_comment/2)
    end
  end

  defp parse_comment(comment, what) do
    with {:ok, id} <- Input.pos_integer(comment, "id", what),
         {:ok, author} <- Actor.field(comment, "user", what),
         {:ok, number} <- Comment.url_number(comment, "pull_request_url", @pull_url, what),
         {:ok, at} <- Input.time(comment, "created_at", what) do
      {:ok, %__MODULE__{id: id, author: author, number: number, at: at}}
    end
  end
end
