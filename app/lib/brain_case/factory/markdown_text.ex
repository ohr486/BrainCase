defmodule BrainCase.Factory.MarkdownText do
  @moduledoc """
  Markdown の本文を1行ずつ読み、GitHub の画面で地の文として見える行を取り出す。

  PR の本文の、満たしたとした項目 (`BrainCase.Factory.ChecklistFill`) と、つなぐ Issue の行
  (`BrainCase.Factory.LinkedIssue`) を、人がマージの前に画面で読むのと同じ見え方で読むため、ここの1か所に置く (#203)。

  画面の仕組み (CommonMark / GFM) をすべて写すと、大きな部品になり、写し漏れが穴になる。そこで、見え方が
  はっきり決まる簡単な形だけを読み、それ以外の形が出たら、その行から本文の終わりまでを、画面で見えるか
  分からない行 (`:uncertain`) にする (#205)。読む側は、見えるか分からない行を、埋めたりつないだりする根拠には
  使わず、止める根拠 (要確認の行、2つ目の `Issue:` の行) には使う。見分けを誤っても、使わない側に倒れる。

  読む簡単な形:

  - コードブロック: 字下げが3つまでの印で開き、閉じる行まで外す (見分け方は `BrainCase.Factory.CodeFence`)
  - コメントの塊: 引用とリストの外の、行の頭 (字下げなし) の `<!--` から、`-->` で終わる行まで外す。
    閉じていなければ、本文の終わりまで外す (画面でも、閉じていない `<!--` がその後をすべて隠す)
  - 1行のコメント: `<!--` と、その後の `-->` が1つずつの行。行の頭 (引用とリストの印の後) から `-->` で
    終わるなら、行を外す。行の途中なら、コメントだけを外す (その行と、同じ段落の前の行に、` と \\ と、
    ほかの `<` がないときだけ。インラインのコードや、無効にした印で、画面の見え方が変わるため)
  - 4つ以上の字下げの行: すぐ前の行が、同じ引用の深さの段落の文 (見出し、区切り線、setext の下線、表の行
    ではない地の文か、リストの項目の文) のときだけ、段落やリストの項目の続きとして読む
  - ほかの行は、そのまま見える行にする

  それ以外の形が出たら、その行から本文の終わりまでを、見えるか分からない行にする。例:

  - 行をまたぐ行の途中のコメント、`-->` の後ろに文がある行、引用やリストの中の行をまたぐコメント、HTML の塊
  - リストの印と同じ行のコードブロックの印、4つ以上の字下げで開くコードブロックの印
  - 字下げして開いたコードブロックを、開いた行と3つのどちらよりも深い字下げの行で閉じるもの
    (画面は、リストの中では項目の中身の位置から字下げを数えるので、閉じるか決まらない)
  - すぐ前が段落の文ではない4つ以上の字下げの行 (画面では、字下げのコードブロックになる)
  - 字下げのある引用の印、リストの印の後の引用の印 (リストと引用が重なる所)

  工場の機能 (`BrainCase.Factory`) の中からだけ呼ぶ (公開の API ではない)。
  """

  alias BrainCase.Factory.CodeFence

  @typedoc "画面で見える (`:visible`) か、見えるか分からない (`:uncertain`) か"
  @type visibility :: :visible | :uncertain

  @typedoc "行。見える行は、1行のコメントを外した文。見えるか分からない行は、元の行"
  @type line :: {visibility(), String.t()}

  @comment_open "<!--"
  @comment_close "-->"
  @indented_code 4
  @list_marker ~r/^[ \t]*(?:[-*+]|\d{1,9}[.)])(?:[ \t]+|$)/
  @fence_mark ~r/^(?:`{3,}|~{3,})/
  # 行の途中のコメントのそばにあると、画面の見え方が変わる字 (インラインのコード、無効にした印、HTML)
  @risky ~r/[`\\<]/

  # 引用の印 (字下げのあるもの。行の頭の字下げなしの印の後も見る)
  @indented_quote ~r/^(?:> ?)*+[ \t]+>/
  # 段落の文にならない行 (見出し、区切り線、setext の下線、表の行)
  @not_paragraph ~r/^(?:\#{1,6}(?:[ \t]|$)|(?:[-*_][ \t]*){3,}$|(?:=+|-+)[ \t]*$)|\|/
  @fence_close_indent 3

  # paragraph は、前の行が段落の文なら、その引用の深さ。そうでなければ nil
  @initial %{mode: :normal, fence: nil, paragraph: nil, risky_paragraph: false}

  @doc """
  本文の行を、元の順で返す。画面で見えない行 (コメントとコードブロック) は外す。行の終わりの CR は残す。

      iex> BrainCase.Factory.MarkdownText.lines("a\\n```\\nb\\n```\\nc<!-- d -->\\ne")
      [{:visible, "a"}, {:visible, "c"}, {:visible, "e"}]
  """
  @spec lines(String.t()) :: [line()]
  def lines(body), do: body |> String.split("\n") |> walk(@initial, [])

  defp walk([], _state, acc), do: acc |> Enum.reverse() |> List.flatten()

  defp walk([line | rest], %{mode: :uncertain} = state, acc),
    do: walk(rest, state, [{:uncertain, line} | acc])

  defp walk([line | rest], state, acc) do
    case step(line, state) do
      :uncertain -> walk(rest, %{state | mode: :uncertain}, [{:uncertain, line} | acc])
      {emitted, state} -> walk(rest, state, [emitted | acc])
    end
  end

  # コメントの塊の中。`-->` で終わる行で閉じる
  defp step(line, %{mode: :comment} = state) do
    cond do
      not String.contains?(line, @comment_close) -> {[], state}
      ends_after_close?(line) -> {[], %{state | mode: :normal, paragraph: nil}}
      true -> :uncertain
    end
  end

  defp step(line, %{fence: %CodeFence{} = fence} = state) do
    case CodeFence.next(fence, line) do
      {:code, next} ->
        # CodeFence が閉じた行 (next が nil) だけ、画面でも閉じるかを確かめる
        if shallower?(fence, line) or (next == nil and deep_closing?(fence, line)),
          do: :uncertain,
          else: {[], %{state | fence: next}}

      {:text, nil} ->
        step(line, %{state | fence: nil})

      {:text, :off} ->
        :uncertain
    end
  end

  defp step(line, state) do
    # 行の頭の読み分けは、行の終わりの CR (CRLF の本文) を外した行でする (正規表現の $ が CR の前で当たらないため)。
    # 出す行は、元の行のまま
    probe = String.replace_suffix(line, "\r", "")
    {depth, content} = CodeFence.strip_quotes(probe, :all)
    {has_marker, block} = block_text(content)
    indent = CodeFence.indent_width(content)

    paragraph = paragraph_depth(block, depth)

    cond do
      blank?(content) ->
        {[{:visible, line}], %{state | paragraph: nil, risky_paragraph: false}}

      nested_quote?(probe, content, block) ->
        :uncertain

      Regex.match?(@fence_mark, block) ->
        fence(line, state, has_marker, paragraph)

      indent >= @indented_code and state.paragraph != depth ->
        :uncertain

      true ->
        content_line(line, block, state, {top_level?(depth, has_marker, indent), paragraph})
    end
  end

  # 字下げのある引用の印、リストの印の後の引用の印、4つ以上の字下げの引用の印 (リストの中の引用かもしれない)
  defp nested_quote?(line, content, block) do
    Regex.match?(@indented_quote, line) or String.starts_with?(String.trim_leading(content), ">") or
      String.starts_with?(block, ">")
  end

  # 段落の文になる行なら、その引用の深さ (次の行の4つ以上の字下げが、段落やリストの項目の続きになる)
  defp paragraph_depth("", _depth), do: nil

  defp paragraph_depth(block, depth),
    do: if(Regex.match?(@not_paragraph, block), do: nil, else: depth)

  # 引用とリストの外の、字下げのない行か
  defp top_level?(depth, has_marker, indent), do: depth == 0 and not has_marker and indent == 0

  # 引用とリストの印の後の中身で分ける
  defp content_line(line, block, state, {top_level, paragraph}) do
    cond do
      String.starts_with?(block, @comment_open) -> comment_block(line, state, top_level)
      String.starts_with?(block, "<") -> :uncertain
      String.contains?(line, @comment_open) -> inline_comment(line, state, paragraph)
      true -> text(line, line, state, paragraph)
    end
  end

  # コードブロックを開く行。リストの印と同じ行のものと、4つ以上の字下げのものは読まない
  defp fence(_line, _state, true, _paragraph), do: :uncertain

  defp fence(line, state, false, paragraph) do
    case CodeFence.next(nil, line) do
      {:code, fence} -> {[], %{state | fence: fence, paragraph: nil, risky_paragraph: false}}
      {:text, nil} -> text(line, line, state, paragraph)
      {:text, :off} -> :uncertain
    end
  end

  # 字下げして開いたコードブロック (リストの中かもしれない) の中に、開く行より浅い字下げの行があるか。
  # リストの中なら、画面ではリストとコードブロックがそこで終わり、後ろの読み方が変わる
  defp shallower?(%CodeFence{indent: indent}, line) do
    {_depth, content} = CodeFence.strip_quotes(line, :all)
    indent > 0 and not blank?(content) and CodeFence.indent_width(content) < indent
  end

  # CodeFence が閉じた行が、画面でも閉じるか分からないか。字下げして開いたもの (リストの中かもしれない) を、
  # 開いた行と3つのどちらよりも深い字下げの行で閉じると、画面では、項目の中身の位置から数えて閉じないことがある
  defp deep_closing?(%CodeFence{indent: indent}, line) do
    {_depth, content} = CodeFence.strip_quotes(line, :all)
    CodeFence.indent_width(content) > max(indent, @fence_close_indent)
  end

  # 行の頭の `<!--`。1行で `-->` で終わるものか、引用とリストの外の字下げなしの塊だけを読む
  defp comment_block(line, state, top_level) do
    state = %{state | paragraph: nil, risky_paragraph: false}

    cond do
      count(line, @comment_open) != 1 -> :uncertain
      String.contains?(line, @comment_close) -> closed_block(line, state)
      top_level -> {[], %{state | mode: :comment}}
      true -> :uncertain
    end
  end

  defp closed_block(line, state),
    do: if(ends_after_close?(line), do: {[], state}, else: :uncertain)

  # 行の途中の `<!--`。同じ行で閉じる1つだけを外す。`<!-->` と `<!--->` は、そこで閉じる
  # (`-->` は `<!--` の `--` から探す)
  defp inline_comment(line, state, paragraph) do
    with false <- state.risky_paragraph,
         1 <- count(line, @comment_open),
         [before, after_open] <- String.split(line, @comment_open, parts: 2),
         [_comment, after_close] <- String.split("--" <> after_open, @comment_close, parts: 2),
         false <- Regex.match?(@risky, before <> after_close) do
      text(before <> after_close, line, state, paragraph)
    else
      _other -> :uncertain
    end
  end

  defp text(shown, line, state, paragraph) do
    risky = state.risky_paragraph or Regex.match?(@risky, line)
    {[{:visible, shown}], %{state | paragraph: paragraph, risky_paragraph: risky}}
  end

  # 最初の `-->` の後ろが空白だけか (後ろに文があると、画面ではその文が出る)
  defp ends_after_close?(line) do
    [_comment, after_close] = String.split(line, @comment_close, parts: 2)
    blank?(after_close)
  end

  defp count(line, pattern), do: length(String.split(line, pattern)) - 1

  # リストの印を外した、行の中身。リストの印があったかも返す
  defp block_text(content) do
    case Regex.run(@list_marker, content) do
      [marker] ->
        {_marker, block} =
          block_text(
            binary_part(content, byte_size(marker), byte_size(content) - byte_size(marker))
          )

        {true, block}

      nil ->
        {false, String.trim_leading(content)}
    end
  end

  defp blank?(line), do: String.trim(line) == ""
end
