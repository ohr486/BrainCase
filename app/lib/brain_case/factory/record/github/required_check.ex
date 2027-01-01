defmodule BrainCase.Factory.Record.GitHub.RequiredCheck do
  @moduledoc """
  PR の向き先のブランチに効いているルール (REST API の `GET /repos/{owner}/{repo}/rules/branches/{branch}` の JSON の
  配列) から、必須のチェック (`required_status_checks`) を読み、構造体にする。ほかのルールは除く。

  PR の記録 (`BrainCase.Factory.Record.PullRequest`) で、必須のチェックが通った時刻に使う。必須のチェックの一覧を、
  ワークフローやコードに写さないため (正本は ruleset)。

  公開の API (ソフトウェアアーキテクチャの ADR の決まり3): 記録の Mix のタスク (`mix brain_case.factory.*`) から呼ぶ。
  """

  alias BrainCase.Factory.Record.Input

  @enforce_keys [:context, :integration_id]
  defstruct [:context, :integration_id]

  @typedoc "context: チェックの名前。integration_id: 出どころの App の ID (決めていなければ nil)"
  @type t :: %__MODULE__{context: String.t(), integration_id: pos_integer() | nil}

  @doc "ブランチのルールの JSON から、必須のチェックを読み、構造体のリストを返す"
  @spec parse_list(String.t()) :: {:ok, [t()]} | {:error, String.t()}
  def parse_list(json) do
    with {:ok, rules} <- Input.list(json, "rules"),
         {:ok, checks} <-
           rules
           |> Enum.filter(&(&1["type"] == "required_status_checks"))
           |> Input.map_all("rules", &parse_rule/2) do
      {:ok, Enum.concat(checks)}
    end
  end

  defp parse_rule(rule, what) do
    checks_what = "#{what}.parameters.required_status_checks"

    with {:ok, parameters} <- Input.object_field(rule, "parameters", what),
         {:ok, checks} <- Input.objects(parameters["required_status_checks"], checks_what) do
      Input.map_all(checks, checks_what, &parse_check/2)
    end
  end

  defp parse_check(check, what) do
    with {:ok, context} <- Input.string(check, "context", what),
         {:ok, integration_id} <- Input.optional_pos_integer(check, "integration_id", what) do
      {:ok, %__MODULE__{context: context, integration_id: integration_id}}
    end
  end
end
