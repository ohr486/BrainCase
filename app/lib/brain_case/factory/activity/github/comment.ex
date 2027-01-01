defmodule BrainCase.Factory.Activity.GitHub.Comment do
  @moduledoc """
  Issue と PR の会話へのコメント (REST API の `GET /repos/{owner}/{repo}/issues/comments` の JSON の配列) を読み、
  構造体にする。

  利用状況 (`BrainCase.Factory.Activity`) で、`comment_created` と `factory_review_created` に使う。本文は、最初の行が
  工場のレビューの印で始まるかだけを読み、構造体にも記録にも残さない (templates/brain/README.md の「利用状況」)。

  公開の API (ソフトウェアアーキテクチャの ADR の決まり3): 利用状況の Mix のタスク (`mix brain_case.factory.record_activity`)
  から呼ぶ。
  """

  alias BrainCase.Factory.Activity.GitHub.Account
  alias BrainCase.Factory.Record.Input

  # 工場の AI のレビューのコメントの最初の行の印 (brain/policy/constraints-and-settings.md の「工場の AI のレビュー」)。
  # .github/workflows/factory-review.yml がレビューを数えるときと同じく、本文がこの印で始まるかで見る (印の後に同じ行で
  # 文が続いても、工場のレビューにする)
  @factory_review_marker "<!-- braincase:factory-review -->"

  # コメントがつながる Issue か PR の番号 (issue_url の終わり)
  @issue_url ~r{/issues/(\d+)$}

  @enforce_keys [:id, :author, :number, :factory_review_marker?, :at]
  defstruct @enforce_keys

  @typedoc """
  id: コメントの id。author: 書いたアカウント (分からなければ nil)。number: Issue か PR の番号。
  factory_review_marker?: 本文が工場のレビューの印で始まるなら true。at: 書いた時刻
  """
  @type t :: %__MODULE__{
          id: pos_integer(),
          author: Account.t() | nil,
          number: pos_integer(),
          factory_review_marker?: boolean(),
          at: DateTime.t()
        }

  @doc "工場の AI のレビューの印"
  @spec factory_review_marker() :: String.t()
  def factory_review_marker, do: @factory_review_marker

  @doc "コメントの JSON を読み、構造体のリストを返す"
  @spec parse_list(String.t()) :: Input.result([t()])
  def parse_list(json) do
    with {:ok, comments} <- Input.list(json, "comments") do
      Input.map_all(comments, "comments", &parse_comment/2)
    end
  end

  defp parse_comment(comment, what) do
    with {:ok, id} <- Input.pos_integer(comment, "id", what),
         {:ok, author} <- Account.field(comment, "user", what),
         {:ok, number} <- url_number(comment, "issue_url", @issue_url, what),
         {:ok, body} <- Input.optional_string(comment, "body", what),
         {:ok, at} <- Input.time(comment, "created_at", what) do
      {:ok,
       %__MODULE__{
         id: id,
         author: author,
         number: number,
         factory_review_marker?: String.starts_with?(body || "", @factory_review_marker),
         at: at
       }}
    end
  end

  @doc false
  # URL の終わりの番号を読む (レビューと行へのコメントの pull_request_url も同じ読み方)
  @spec url_number(map(), String.t(), Regex.t(), String.t()) :: Input.result(pos_integer())
  def url_number(map, key, pattern, what) do
    with {:ok, url} <- Input.string(map, key, what),
         [_url, number] <- Regex.run(pattern, url),
         number when number > 0 <- String.to_integer(number) do
      {:ok, number}
    else
      {:error, _message} = error -> error
      _other -> {:error, "#{what}.#{key} の終わりに番号がない"}
    end
  end
end
