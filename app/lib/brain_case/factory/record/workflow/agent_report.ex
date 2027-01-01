defmodule BrainCase.Factory.Record.Workflow.AgentReport do
  @moduledoc """
  工場のワークフローが、エージェントを動かした後に、エージェントの実行の結果のファイル (`execution_file`) から
  取り出して書く JSON を読み、構造体にする。

      {"subtype": "success", "num_turns": 17, "total_cost_usd": 0.57, "model": "claude-opus-5-5"}

  どの実行の種類 (`implement`、`fix`、`review`) の申告かは、呼ぶ側が、ワークフローが決めたファイルの名前
  (`<実行の種類>.agent_report.json`) から読んで渡す。中身に `job_type` があっても見ない。中身はエージェントが書き換えられる
  ので、ほかの種類の申告になりすませないようにするため。

  - `subtype`: 実行の終わり方 (Claude Code の結果のメッセージの `subtype`。`success`、`error_max_turns`、
    `error_max_budget_usd`、`error_during_execution` など)
  - `num_turns`、`total_cost_usd`、`model`: ターン数、見積もりの額、モデル

  どの値も、分からなければ null にする。これらはエージェントのジョブの中にしかない、エージェントの申告の値である。
  エージェントは裏でプロセスを残せるので、わざと書き換えればごまかせる (工場の判断の ADR の守りの決まり1と同じ理由)。
  昇格の判断に使う値 (人の介入、マージ) には使わない (templates/brain/README.md の「工場の実行の記録」)。

  記録は公開のブランチに書き足すだけで消せないので、エージェントが好きな文を書けないようにする。記録に書く文字列は
  `model` だけで、モデルの名前の形 (英小文字、数字、`.`、`-`、`[`、`]` で 64 字まで。`claude-opus-5-5` など) の
  ときだけ使い、ほかは null にする。`subtype` は決まった値と照らすだけで、記録に書かない。

  エージェントの実行の記録 (`BrainCase.Factory.Record.AgentRun`) の、ターン数、見積もりの額、モデル、上限に当たったかに使う。

  公開の API (ソフトウェアアーキテクチャの ADR の決まり3): 記録の Mix のタスク (`mix brain_case.factory.*`) から呼ぶ。
  """

  alias BrainCase.Factory.Record.Input

  @model ~r/\A[a-z0-9][a-z0-9.\-\[\]]{0,63}\z/

  @enforce_keys [:job_type, :subtype, :turns, :cost_usd, :model]
  defstruct [:job_type, :subtype, :turns, :cost_usd, :model]

  @type t :: %__MODULE__{
          job_type: String.t(),
          subtype: String.t() | nil,
          turns: non_neg_integer() | nil,
          cost_usd: number() | nil,
          model: String.t() | nil
        }

  @doc "実行の種類 `job_type` のエージェントの申告の値の JSON を読み、構造体を返す"
  @spec parse(String.t(), String.t()) :: {:ok, t()} | {:error, String.t()}
  def parse(json, job_type) do
    what = "agent_report"

    with {:ok, report} <- Input.object(json, what),
         {:ok, subtype} <- Input.optional_string(report, "subtype", what),
         {:ok, turns} <- Input.optional_non_neg_integer(report, "num_turns", what),
         {:ok, cost_usd} <- Input.optional_number(report, "total_cost_usd", what),
         {:ok, model} <- Input.optional_string(report, "model", what) do
      {:ok,
       %__MODULE__{
         job_type: job_type,
         subtype: subtype,
         turns: turns,
         cost_usd: cost_usd,
         model: model(model)
       }}
    end
  end

  defp model(model) when is_binary(model),
    do: if(Regex.match?(@model, model), do: model, else: nil)

  defp model(nil), do: nil
end
