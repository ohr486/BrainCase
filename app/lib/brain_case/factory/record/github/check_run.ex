defmodule BrainCase.Factory.Record.GitHub.CheckRun do
  @moduledoc """
  PR の先頭のコミットのチェック (REST API の `GET /repos/{owner}/{repo}/commits/{ref}/check-runs` の `check_runs` を、
  全部のページで1つの配列にまとめたもの) を読み、構造体にする。

  PR の記録 (`BrainCase.Factory.Record.PullRequest`) で、必須のチェックが通った時刻に使う。

  公開の API (ソフトウェアアーキテクチャの ADR の決まり3): 記録の Mix のタスク (`mix brain_case.factory.*`) から呼ぶ。
  """

  alias BrainCase.Factory.Record.Input

  @enforce_keys [:name, :app_id, :conclusion, :completed_at]
  defstruct [:name, :app_id, :conclusion, :completed_at]

  @typedoc """
  name: チェックの名前。app_id: 出どころの App の ID (分からなければ nil)。
  conclusion: 結果 (まだなら nil)。completed_at: 終わった時刻 (まだなら nil)
  """
  @type t :: %__MODULE__{
          name: String.t(),
          app_id: pos_integer() | nil,
          conclusion: String.t() | nil,
          completed_at: DateTime.t() | nil
        }

  @doc "チェックの JSON の配列を読み、構造体のリストを返す"
  @spec parse_list(String.t()) :: {:ok, [t()]} | {:error, String.t()}
  def parse_list(json) do
    with {:ok, runs} <- Input.list(json, "check_runs") do
      Input.map_all(runs, "check_runs", &parse_run/2)
    end
  end

  defp parse_run(run, what) do
    with {:ok, name} <- Input.string(run, "name", what),
         {:ok, conclusion} <- Input.optional_string(run, "conclusion", what),
         {:ok, completed_at} <- Input.optional_time(run, "completed_at", what) do
      {:ok,
       %__MODULE__{
         name: name,
         app_id: app_id(run["app"]),
         conclusion: conclusion,
         completed_at: completed_at
       }}
    end
  end

  defp app_id(%{"id" => id}) when is_integer(id), do: id
  defp app_id(_app), do: nil
end
