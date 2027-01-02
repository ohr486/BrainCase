defmodule BrainCase.Factory.CodeFence do
  @moduledoc """
  Markdown の本文を1行ずつ読むときに、行がコードブロック (``` か ~~~ で囲んだところ) の中かを見分ける。

  コードブロックの中のチェックボックスや見出しは、例として書いたものなので、
  `BrainCase.Factory.IssueChecklist` (埋めていないものを数える) と `BrainCase.Factory.ChecklistFill` (埋める) のどちらも扱わない。
  見分け方をそろえるため、ここの1か所に置く。

  見分け方は、GitHub の画面 (CommonMark / GFM) に近づけてある (#205)。

  - 開く行: 引用の印 (`>`) と字下げの後に、同じ印が3つ以上。``` で開く行の後ろ (言語の名前など) には ` を書けない
  - 閉じる行: 開いたときと同じ印が、開いたときの数以上あり、後ろは空白だけ (```` で開いたら ``` では閉じない。
    ```elixir の行では閉じない)。字下げなしで開いたものは、字下げが3つまでの行だけで閉じる。字下げして開いたもの
    (リストの中かもしれない) は、字下げを見ずに閉じる。画面は、リストの中では項目の中身の位置から字下げを数えるが、
    本文だけでは中身の位置が決まらないため。深い字下げの行で閉じると、画面と違うことがある (PR の本文を読む
    `BrainCase.Factory.MarkdownText` は、そういう行から後を見えるか分からない行にする)
  - 引用の中で開いたコードブロックは、引用が終わる (印が減る) と閉じる
  - 字下げが3つまでの印は、開く行とみなす (字下げしたものは、リストの中のコードブロックかもしれない)
  - 見分けない形: リストの印と同じ行の印 (`- ```` など)、リストの印の後の引用の印 (`- > ` など)、
    字下げのある引用の印 (リストの中の引用かもしれない)、4つ以上の字下げの印、`<` で始まる行とリストの印の後が
    `<` の行 (HTML の塊やコメント。中の ``` は印にならない)、字下げして開いたコードブロックの中の、開く行より
    浅い字下げの行 (リストの中なら、項目とコードブロックがそこで終わる)。画面では開くか閉じるか決まらない
    (リストの中のコードブロック、字下げのコードブロックの中の文、段落の続き、HTML の塊など) ので、
    その行から本文の終わりまで、コードブロックを見分けない (`:off`。どの行もコードブロックの外とする)。
    Issue の本文では、画面で見える埋めていないチェックボックスを数え漏らさない側に倒す (画面ではコードの中のものも
    数えることがある)。PR の本文を読む `BrainCase.Factory.MarkdownText` は、`:off` の行から後を、見えるか分からない行にする

  工場の機能 (`BrainCase.Factory`) の中からだけ呼ぶ (公開の API ではない)。
  """

  # 引用の印 1つ (前に3つまでの空白、後ろに1つの空白)
  @quote_marker ~r/^ {0,3}> ?/
  @opening ~r/^([ \t]*)(`{3,}|~{3,})(.*)$/
  @closing ~r/^ {0,3}(`{3,}|~{3,})[ \t]*\r?$/
  @closing_any_indent ~r/^[ \t]*(`{3,}|~{3,})[ \t]*\r?$/
  @indented_code 4
  # リストの印の後の、引用の印か、HTML の始まりか、コードブロックの印
  @list_then_quote_or_fence ~r/^[ \t]*(?:[-*+]|\d{1,9}[.)])[ \t]+(?:>|<|`{3,}|~{3,})/
  # 字下げのある引用の印 (行の頭の字下げなしの印の後も見る)
  @indented_quote ~r/^(?:> ?)*+[ \t]+>/
  # HTML の塊やコメントの始まり。リストの項目の中では、画面は項目の中身の位置から字下げを数えるので、字下げを問わない
  @html_start ~r/^[ \t]*</

  @enforce_keys [:char, :length, :depth, :indent]
  defstruct @enforce_keys

  @typedoc """
  開いているコードブロック。char は印 (` か ~)、length は開いたときの印の数、depth は引用の深さ、indent は字下げの幅
  """
  @type t :: %__MODULE__{
          char: String.t(),
          length: pos_integer(),
          depth: non_neg_integer(),
          indent: non_neg_integer()
        }

  @typedoc "開いているコードブロック。コードブロックの外なら nil。見分けない形の後は :off"
  @type state :: t() | nil | :off

  @doc """
  前の行までの状態と今の行から、今の行がコードブロックの外 (`:text`) か、
  中か印の行 (`:code`) かと、次の行に渡す状態を返す。最初の行には nil を渡す。
  """
  @spec next(state(), String.t()) :: {:text | :code, state()}
  def next(:off, _line), do: {:text, :off}

  def next(nil, line) do
    {depth, rest} = strip_quotes(line, :all)

    cond do
      indented_quote?(line) or Regex.match?(@list_then_quote_or_fence, rest) or
          Regex.match?(@html_start, rest) ->
        {:text, :off}

      fence = opening(rest) ->
        open(%{fence | depth: depth})

      true ->
        {:text, nil}
    end
  end

  def next(%__MODULE__{} = fence, line) do
    case strip_quotes(line, fence.depth) do
      {depth, _rest} when depth < fence.depth -> next(nil, line)
      {_depth, rest} -> inside(fence, rest)
    end
  end

  defp inside(fence, rest) do
    cond do
      shallower?(fence, rest) -> {:text, :off}
      closing?(fence, rest) -> {:code, nil}
      true -> {:code, fence}
    end
  end

  # 字下げして開いたもの (リストの中かもしれない) の中の、開く行より浅い字下げの、空でない行か
  defp shallower?(%__MODULE__{indent: indent}, rest),
    do: indent > 0 and String.trim(rest) != "" and indent_width(rest) < indent

  defp open(%__MODULE__{indent: indent}) when indent >= @indented_code, do: {:text, :off}
  defp open(fence), do: {:code, fence}

  @doc "字下げのある引用の印があるか (リストの中の引用かもしれない)"
  @spec indented_quote?(String.t()) :: boolean()
  def indented_quote?(line), do: Regex.match?(@indented_quote, line)

  @doc """
  行の頭の引用の印を外し、外した数と残りを返す。`limit` は外す数の上限 (`:all` なら、あるだけ外す)
  """
  @spec strip_quotes(String.t(), non_neg_integer() | :all) :: {non_neg_integer(), String.t()}
  def strip_quotes(line, limit), do: strip_quotes(line, limit, 0)

  defp strip_quotes(line, limit, depth) when limit == :all or depth < limit do
    case Regex.run(@quote_marker, line) do
      [marker] -> strip_quotes(drop_prefix(line, marker), limit, depth + 1)
      nil -> {depth, line}
    end
  end

  defp strip_quotes(line, _limit, depth), do: {depth, line}

  @doc "字下げの幅 (タブは4つの空白とみなす)"
  @spec indent_width(String.t()) :: non_neg_integer()
  def indent_width(text) do
    text
    |> String.graphemes()
    |> Enum.reduce_while(0, fn
      " ", width -> {:cont, width + 1}
      "\t", width -> {:cont, width + 4}
      _other, width -> {:halt, width}
    end)
  end

  defp drop_prefix(line, prefix),
    do: binary_part(line, byte_size(prefix), byte_size(line) - byte_size(prefix))

  defp opening(rest) do
    case Regex.run(@opening, rest, capture: :all_but_first) do
      [indent, marks, info] ->
        char = String.first(marks)

        if char == "`" and String.contains?(info, "`"),
          do: nil,
          else: %__MODULE__{
            char: char,
            length: String.length(marks),
            depth: 0,
            indent: indent_width(indent)
          }

      nil ->
        nil
    end
  end

  defp closing?(fence, rest) do
    pattern = if fence.indent == 0, do: @closing, else: @closing_any_indent

    case Regex.run(pattern, rest, capture: :all_but_first) do
      [marks] -> String.first(marks) == fence.char and String.length(marks) >= fence.length
      nil -> false
    end
  end
end
