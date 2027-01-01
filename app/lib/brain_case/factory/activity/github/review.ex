defmodule BrainCase.Factory.Activity.GitHub.Review do
  @moduledoc """
  PR のレビュー (REST API の `GET /repos/{owner}/{repo}/pulls/{pull_number}/reviews` の JSON の配列。ワークフローが、
  期間の中に変わった PR の分を1つの配列にまとめる) を読み、構造体にする。本文は読まない。

  利用状況 (`BrainCase.Factory.Activity`) で、`review_submitted` に使う。

  公開の API (ソフトウェアアーキテクチャの ADR の決まり3): 利用状況の Mix のタスク (`mix brain_case.factory.record_activity`)
  から呼ぶ。
  """

  alias BrainCase.Factory.Activity.GitHub.Account
  alias BrainCase.Factory.Activity.GitHub.Comment
  alias BrainCase.Factory.Record.Input

  @pull_url ~r{/pulls/(\d+)$}

  @enforce_keys [:id, :author, :number, :state, :submitted_at]
  defstruct @enforce_keys

  @typedoc """
  id: レビューの id。author: 書いたアカウント (分からなければ nil)。number: PR の番号。
  state: GitHub のレビューの状態 (`APPROVED`、`PENDING` など。取り込むときの状態)。
  submitted_at: 出した時刻 (下書きのレビューは nil)
  """
  @type t :: %__MODULE__{
          id: pos_integer(),
          author: Account.t() | nil,
          number: pos_integer(),
          state: String.t(),
          submitted_at: DateTime.t() | nil
        }

  @doc "レビューの JSON を読み、構造体のリストを返す"
  @spec parse_list(String.t()) :: Input.result([t()])
  def parse_list(json) do
    with {:ok, reviews} <- Input.list(json, "reviews") do
      Input.map_all(reviews, "reviews", &parse_review/2)
    end
  end

  defp parse_review(review, what) do
    with {:ok, id} <- Input.pos_integer(review, "id", what),
         {:ok, author} <- Account.field(review, "user", what),
         {:ok, number} <- Comment.url_number(review, "pull_request_url", @pull_url, what),
         {:ok, state} <- Input.string(review, "state", what),
         {:ok, submitted_at} <- Input.optional_time(review, "submitted_at", what) do
      {:ok,
       %__MODULE__{
         id: id,
         author: author,
         number: number,
         state: state,
         submitted_at: submitted_at
       }}
    end
  end
end
