defmodule BrainCase.Factory.IssueCheck.Issue do
  @moduledoc """
  テンプレートの確かめ (`BrainCase.Factory.IssueCheck`) に使う、Issue の中身。

  GitHub の issues のイベントから、境界 (`BrainCase.Factory.IssueCheck.Event.parse/1`) で一度だけ読んで作る。
  判断の関数は、この構造体を受け取る (ソフトウェアアーキテクチャの ADR の決まり7。#103)。

  公開の API (同じ ADR の決まり3): 工場の機能 (`BrainCase.Factory`) の外にある、
  工場の Mix のタスク (`mix brain_case.factory.*`) から呼ぶ。
  """

  @enforce_keys [:body, :labels, :created_at]
  defstruct [:body, :labels, :created_at]

  @typedoc """
  - body: Issue の本文 (誰でも書ける外からの入力。null なら nil)
  - labels: 付いているラベルの名前
  - created_at: Issue を作った日時
  """
  @type t :: %__MODULE__{
          body: String.t() | nil,
          labels: [String.t()],
          created_at: DateTime.t()
        }
end
