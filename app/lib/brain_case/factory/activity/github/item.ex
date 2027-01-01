defmodule BrainCase.Factory.Activity.GitHub.Item do
  @moduledoc """
  Issue と PR の一覧 (REST API の `GET /repos/{owner}/{repo}/issues?state=all` の JSON の配列。PR も入る) を読み、
  構造体にする。

  利用状況 (`BrainCase.Factory.Activity`) で、作った出来事 (`issue_opened`、`pr_opened`)、番号が Issue か PR か、
  作業の Issue の作業者のラベル (`worker:*`) に使う。タイトルと本文は読まない。

  公開の API (ソフトウェアアーキテクチャの ADR の決まり3): 利用状況の Mix のタスク (`mix brain_case.factory.record_activity`)
  から呼ぶ。
  """

  alias BrainCase.Factory.Activity.GitHub.Account
  alias BrainCase.Factory.Record.Input

  @enforce_keys [:number, :pull_request?, :author, :labels, :created_at]
  defstruct @enforce_keys

  @typedoc """
  number: 番号。pull_request?: PR なら true。author: 作ったアカウント (分からなければ nil)。
  labels: 今のラベルの名前。created_at: 作った時刻
  """
  @type t :: %__MODULE__{
          number: pos_integer(),
          pull_request?: boolean(),
          author: Account.t() | nil,
          labels: [String.t()],
          created_at: DateTime.t()
        }

  @doc "Issue と PR の一覧の JSON を読み、構造体のリストを返す"
  @spec parse_list(String.t()) :: Input.result([t()])
  def parse_list(json) do
    with {:ok, items} <- Input.list(json, "issues") do
      Input.map_all(items, "issues", &parse_item/2)
    end
  end

  defp parse_item(item, what) do
    with {:ok, number} <- Input.pos_integer(item, "number", what),
         {:ok, author} <- Account.field(item, "user", what),
         {:ok, labels} <- labels(item, what),
         {:ok, created_at} <- Input.time(item, "created_at", what) do
      {:ok,
       %__MODULE__{
         number: number,
         pull_request?: is_map(item["pull_request"]),
         author: author,
         labels: labels,
         created_at: created_at
       }}
    end
  end

  defp labels(item, what) do
    with {:ok, labels} <- Input.objects(Map.get(item, "labels", []), "#{what}.labels") do
      Input.map_all(labels, "#{what}.labels", &Input.string(&1, "name", &2))
    end
  end
end
