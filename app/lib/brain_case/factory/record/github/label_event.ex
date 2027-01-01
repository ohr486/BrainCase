defmodule BrainCase.Factory.Record.GitHub.LabelEvent do
  @moduledoc """
  Issue の出来事 (REST API の `GET /repos/{owner}/{repo}/issues/{issue_number}/events` の JSON の配列) のうち、
  ラベルを付けたもの (`event` が `labeled`) を読み、構造体にする。ほかの出来事は読まずに除く。

  PR の記録 (`BrainCase.Factory.Record.PullRequest`) で、工場が実装を始めてよい印 (`factory:ready`) を付けた時刻に使う。

  公開の API (ソフトウェアアーキテクチャの ADR の決まり3): 記録の Mix のタスク (`mix brain_case.factory.*`) から呼ぶ。
  """

  alias BrainCase.Factory.Record.Input

  @enforce_keys [:label, :at]
  defstruct [:label, :at]

  @typedoc "label: 付けたラベルの名前。at: 付けた時刻"
  @type t :: %__MODULE__{label: String.t(), at: DateTime.t()}

  @doc "Issue の出来事の JSON から、ラベルを付けた出来事を読み、構造体のリストを返す"
  @spec parse_list(String.t()) :: {:ok, [t()]} | {:error, String.t()}
  def parse_list(json) do
    with {:ok, events} <- Input.list(json, "issue_events") do
      events
      |> Enum.filter(&(&1["event"] == "labeled"))
      |> Input.map_all("issue_events", &parse_event/2)
    end
  end

  defp parse_event(event, what) do
    with {:ok, label} <- Input.object_field(event, "label", what),
         {:ok, name} <- Input.string(label, "name", "#{what}.label"),
         {:ok, at} <- Input.time(event, "created_at", what) do
      {:ok, %__MODULE__{label: name, at: at}}
    end
  end
end
