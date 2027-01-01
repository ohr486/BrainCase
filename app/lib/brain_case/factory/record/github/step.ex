defmodule BrainCase.Factory.Record.GitHub.Step do
  @moduledoc """
  ジョブの step (ジョブの一覧の JSON の `steps` の要素) を読み、構造体にする。

  公開の API (ソフトウェアアーキテクチャの ADR の決まり3): ジョブを読むモジュール (`BrainCase.Factory.Record.GitHub.Job`)
  から呼ぶ。
  """

  alias BrainCase.Factory.Record.Input

  @enforce_keys [:name, :conclusion, :started_at, :completed_at]
  defstruct [:name, :conclusion, :started_at, :completed_at]

  @typedoc """
  name: step の名前。conclusion: 結果 (`success`、`failure`、`cancelled`、`skipped` など。まだなら nil)。
  started_at、completed_at: 始まった時刻と終わった時刻 (まだなら nil)
  """
  @type t :: %__MODULE__{
          name: String.t(),
          conclusion: String.t() | nil,
          started_at: DateTime.t() | nil,
          completed_at: DateTime.t() | nil
        }

  @doc "step の JSON のオブジェクトを読み、構造体を返す。`what` は、エラーの文に書く入力の名前"
  @spec parse(map(), String.t()) :: {:ok, t()} | {:error, String.t()}
  def parse(step, what) do
    with {:ok, name} <- Input.string(step, "name", what),
         {:ok, conclusion} <- Input.optional_string(step, "conclusion", what),
         {:ok, started_at} <- Input.optional_time(step, "started_at", what),
         {:ok, completed_at} <- Input.optional_time(step, "completed_at", what) do
      {:ok,
       %__MODULE__{
         name: name,
         conclusion: conclusion,
         started_at: started_at,
         completed_at: completed_at
       }}
    end
  end
end
