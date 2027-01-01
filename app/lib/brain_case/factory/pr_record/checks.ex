defmodule BrainCase.Factory.PrRecord.Checks do
  @moduledoc """
  PR の記録 (`BrainCase.Factory.PrRecord`) の、必須のチェックが通った時刻 (`checks_passed_at`) に使うものを読む。

  - `required/1`: PR の向き先のブランチに効いているルール (`GET /repos/{owner}/{repo}/rules/branches/{branch}` の JSON の
    配列) から、必須のチェック (`required_status_checks`) の名前と、出どころ (`integration_id`) を読む。
    必須のチェックの一覧を、ワークフローやこのコードに写さないため (正本は ruleset)
  - `check_runs/1`: PR の先頭のコミットのチェック (`GET /repos/{owner}/{repo}/commits/{ref}/check-runs` の
    `check_runs` を、全部のページで1つの配列にまとめたもの)

  公開の API (ソフトウェアアーキテクチャの ADR の決まり3): 工場の Mix のタスク (`mix brain_case.factory.*`) から呼ぶ。
  """

  alias BrainCase.Factory.RecordInput

  @typedoc "必須のチェック。context: チェックの名前。integration_id: 出どころの App の ID (決めていなければ nil)"
  @type required_check :: %{context: String.t(), integration_id: pos_integer() | nil}

  @typedoc "チェック。name: 名前。app_id: 出どころの App の ID。conclusion: 結果 (まだなら nil)。completed_at: 終わった時刻"
  @type check_run :: %{
          name: String.t(),
          app_id: pos_integer() | nil,
          conclusion: String.t() | nil,
          completed_at: DateTime.t() | nil
        }

  @doc "ブランチのルールの JSON から、必須のチェックを読む (ほかのルールは除く)"
  @spec required(String.t()) :: {:ok, [required_check()]} | {:error, String.t()}
  def required(json) do
    with {:ok, rules} <- RecordInput.list(json, "rules") do
      rules
      |> Enum.filter(&(&1["type"] == "required_status_checks"))
      |> RecordInput.map_all("rules", &parse_rule/2)
      |> flatten_ok()
    end
  end

  defp parse_rule(rule, what) do
    with {:ok, parameters} <- RecordInput.object_field(rule, "parameters", what),
         {:ok, checks} <-
           RecordInput.objects(
             parameters["required_status_checks"],
             "#{what}.parameters.required_status_checks"
           ) do
      RecordInput.map_all(checks, "#{what}.parameters.required_status_checks", &parse_required/2)
    end
  end

  defp parse_required(check, what) do
    with {:ok, context} <- RecordInput.string(check, "context", what),
         {:ok, integration_id} <- RecordInput.optional_pos_integer(check, "integration_id", what) do
      {:ok, %{context: context, integration_id: integration_id}}
    end
  end

  defp flatten_ok({:ok, lists}), do: {:ok, Enum.concat(lists)}
  defp flatten_ok(error), do: error

  @doc "チェックの JSON の配列を読む"
  @spec check_runs(String.t()) :: {:ok, [check_run()]} | {:error, String.t()}
  def check_runs(json) do
    with {:ok, runs} <- RecordInput.list(json, "check_runs") do
      RecordInput.map_all(runs, "check_runs", &parse_check_run/2)
    end
  end

  defp parse_check_run(run, what) do
    with {:ok, name} <- RecordInput.string(run, "name", what),
         {:ok, conclusion} <- RecordInput.optional_string(run, "conclusion", what),
         {:ok, completed_at} <- RecordInput.optional_time(run, "completed_at", what) do
      {:ok,
       %{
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
