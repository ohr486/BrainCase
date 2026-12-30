defmodule BrainCase.Factory.CodeFence do
  @moduledoc """
  Markdown の本文を1行ずつ読むときに、行がコードブロック (``` か ~~~ で囲んだところ) の中かを見分ける。

  コードブロックの中のチェックボックスや見出しは、例として書いたものなので、
  `BrainCase.Factory.IssueChecklist` (埋めていないものを数える) と `BrainCase.Factory.ChecklistFill` (埋める) のどちらも扱わない。
  見分け方をそろえるため、ここの1か所に置く。

  工場の機能 (`BrainCase.Factory`) の中からだけ呼ぶ (公開の API ではない)。
  """

  @fence ~r/^\s*(```|~~~)/

  @typedoc "開いているコードブロックの印 (``` か ~~~)。コードブロックの外なら nil"
  @type state :: String.t() | nil

  @doc """
  前の行までの状態と今の行から、今の行がコードブロックの外 (`:text`) か、
  中か印の行 (`:code`) かと、次の行に渡す状態を返す。最初の行には nil を渡す。

  コードブロックは、開いたときと同じ印の行でだけ閉じる。
  """
  @spec next(state(), String.t()) :: {:text | :code, state()}
  def next(nil, line) do
    case Regex.run(@fence, line, capture: :all_but_first) do
      [fence] -> {:code, fence}
      nil -> {:text, nil}
    end
  end

  def next(fence, line) do
    if String.starts_with?(String.trim_leading(line), fence),
      do: {:code, nil},
      else: {:code, fence}
  end
end
