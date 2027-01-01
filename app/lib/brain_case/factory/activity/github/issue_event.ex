defmodule BrainCase.Factory.Activity.GitHub.IssueEvent do
  @moduledoc """
  リポジトリの Issue の出来事 (REST API の `GET /repos/{owner}/{repo}/issues/events` の JSON の配列。PR の出来事も入る)
  を読み、構造体にする。

  利用状況 (`BrainCase.Factory.Activity`) で、閉じた、開き直した、マージした、ラベルを付け外しした出来事に使う。
  ほかの出来事 (`referenced`、`mentioned` など) は、種類だけを読み、利用状況が捨てる。

  公開の API (ソフトウェアアーキテクチャの ADR の決まり3): 利用状況の Mix のタスク (`mix brain_case.factory.record_activity`)
  から呼ぶ。
  """

  alias BrainCase.Factory.Activity.GitHub.Account
  alias BrainCase.Factory.Record.Input

  # ラベルの名前を読む出来事
  @label_events ~w(labeled unlabeled)

  @enforce_keys [:id, :event, :account, :number, :pull_request?, :label, :at]
  defstruct @enforce_keys

  @typedoc """
  id: 出来事の id。event: GitHub の出来事の種類 (`closed`、`labeled` など)。account: 動かしたアカウント (分からなければ nil)。
  number: Issue か PR の番号。pull_request?: PR の出来事なら true。label: ラベルの出来事のときだけ、ラベルの名前。
  at: 起きた時刻
  """
  @type t :: %__MODULE__{
          id: pos_integer(),
          event: String.t(),
          account: Account.t() | nil,
          number: pos_integer(),
          pull_request?: boolean(),
          label: String.t() | nil,
          at: DateTime.t()
        }

  @doc "Issue の出来事の JSON を読み、構造体のリストを返す"
  @spec parse_list(String.t()) :: Input.result([t()])
  def parse_list(json) do
    with {:ok, events} <- Input.list(json, "issue_events") do
      Input.map_all(events, "issue_events", &parse_event/2)
    end
  end

  defp parse_event(event, what) do
    with {:ok, id} <- Input.pos_integer(event, "id", what),
         {:ok, name} <- Input.string(event, "event", what),
         {:ok, account} <- Account.field(event, "actor", what),
         {:ok, issue} <- Input.object_field(event, "issue", what),
         {:ok, number} <- Input.pos_integer(issue, "number", "#{what}.issue"),
         {:ok, label} <- label(event, name, what),
         {:ok, at} <- Input.time(event, "created_at", what) do
      {:ok,
       %__MODULE__{
         id: id,
         event: name,
         account: account,
         number: number,
         pull_request?: is_map(issue["pull_request"]),
         label: label,
         at: at
       }}
    end
  end

  defp label(event, name, what) when name in @label_events do
    with {:ok, label} <- Input.object_field(event, "label", what) do
      Input.string(label, "name", "#{what}.label")
    end
  end

  defp label(_event, _name, _what), do: {:ok, nil}
end
