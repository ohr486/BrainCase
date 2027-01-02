defmodule BrainCase.Factory.MarkdownText do
  @moduledoc """
  Markdown の本文を1行ずつ読み、GitHub の画面で地の文として見える行を取り出す。

  PR の本文の、満たしたとした項目 (`BrainCase.Factory.ChecklistFill`) と、つなぐ Issue の行
  (`BrainCase.Factory.LinkedIssue`) を、人がマージの前に画面で読むのと同じ見え方で読むため、ここの1か所に置く (#203)。

  見分け方は、GitHub の画面 (CommonMark / GFM) に近づけてある (#205)。

  - 行の頭 (引用の印とリストの印の後) の `<!--` から、`-->` のある行までは、コメントの塊として外す。
    閉じていなければ、本文の終わりまで外す (画面では、閉じていない `<!--` が、その後をすべて隠す)
  - 行の途中の `<!--` は、同じ行の `-->` までを外す。インラインのコード (`` ` ``) の中の `<!--` は、コメントにしない
  - コードブロックの中の行は外す (見分け方は `BrainCase.Factory.CodeFence`)

  ただし、この読み方は画面の仕組みをすべては写していない。リストの字下げの幅などは、本文だけでは決まらない
  (写すと、大きな Markdown の部品を持つことになる)。そこで、画面で見えるか分からない行は、外さずに
  `:uncertain` の印を付けて返す。読む側は、見えるか分からない行を、埋めたりつないだりする根拠には使わず、
  止める根拠 (要確認の行、2つ目の `Issue:` の行) には使う。こうして、見分けを誤っても、使わない側に倒れる。
  見えるか分からない行にするのは、次のとき。

  - 行の途中の `<!--` が、その行で閉じず、空の行までの後の行に `-->` があるとき (間にリストの項目などがあると、
    画面では段落が終わり、コメントにならないことがある)
  - 引用やリストの中で始まったコメントの塊が、`-->` の前に、引用の印の少ない行か、字下げの浅い行をはさむとき
    (画面では、塊が引用やリストと一緒に終わり、閉じていない `<!--` が本文の終わりまでを隠すことがある)。
    その行から本文の終わりまでを、見えるか分からない行にする
  - コメントの塊の `-->` の後ろに文がある行 (画面では、チェックボックスにならない文として出る)
  - 4つ以上の字下げのコードブロック (画面では、リストの続きのこともある) と、ほかの HTML の塊 (`<details>` など)
  - 前の行から続くかもしれないインラインのコードと、`<!--` が同じ行にあるとき

  工場の機能 (`BrainCase.Factory`) の中からだけ呼ぶ (公開の API ではない)。
  """

  alias BrainCase.Factory.CodeFence
  alias BrainCase.Factory.MarkdownText.Inline

  @typedoc "画面で見える (`:visible`) か、見えるか分からない (`:uncertain`) か"
  @type visibility :: :visible | :uncertain

  @typedoc "行。見える行は、行の途中のコメントを外した文。見えるか分からない行は、元の行"
  @type line :: {visibility(), String.t()}

  @comment_open "<!--"
  @comment_close "-->"
  @indented_code 4
  @list_marker ~r/^[ \t]*(?:[-*+]|\d{1,9}[.)])(?:[ \t]+|$)/
  @raw_html ~r/^<(script|pre|style|textarea)(?:[\s>]|$)/i
  @html_tag ~r/^<\/?[A-Za-z][A-Za-z0-9-]*(?:[\s\/>]|$)/
  # 段落を終わらせるかもしれない行 (見出し、リストの項目、コードブロック、HTML、区切りの線、見出しの下線)
  @block_start ~r/^(?:\#{1,6}(?:\s|$)|(?:[-*+]|\d{1,9}[.)])(?:\s|$)|`{3,}|~{3,}|<|(?:[-*_][ \t]*){3,}$|=+[ \t]*$)/

  @initial %{mode: :normal, fence: nil, blank_before: true, tick: nil}

  @doc """
  本文の行を、元の順で返す。画面で見えない行 (コメントとコードブロック) は外す。行の終わりの CR は残す。

      iex> BrainCase.Factory.MarkdownText.lines("a\\n```\\nb\\n```\\nc<!-- d -->\\ne")
      [{:visible, "a"}, {:visible, "c"}, {:visible, "e"}]
  """
  @spec lines(String.t()) :: [line()]
  def lines(body), do: body |> String.split("\n") |> walk(@initial, [])

  defp walk([], _state, acc), do: acc |> Enum.reverse() |> List.flatten()

  defp walk([line | rest], state, acc) do
    {emitted, rest, state} = step(line, rest, state)
    walk(rest, state, [emitted | acc])
  end

  # 画面で見えるか分からなくなった後 (閉じていない `<!--` が、その後をすべて隠すかもしれない)
  defp step(line, rest, %{mode: :uncertain_rest} = state), do: {[{:uncertain, line}], rest, state}

  # コメントの塊の中
  defp step(line, rest, %{mode: :comment} = state) do
    if String.contains?(line, @comment_close),
      do: {comment_end(line), rest, %{state | mode: :normal, blank_before: false}},
      else: {[], rest, state}
  end

  # HTML の塊 (<details> など) の中で、閉じていない `<!--` があれば、その後をすべて隠すかもしれない
  defp step(line, rest, %{mode: {:html, _close}} = state) do
    if unclosed_comment?(line),
      do: {[{:uncertain, line}], rest, %{state | mode: :uncertain_rest}},
      else: html_line(line, rest, state)
  end

  # 4つ以上の字下げのコードブロック。字下げの少ない行で終わる
  defp step(line, rest, %{mode: :indented} = state) do
    {_depth, content} = CodeFence.strip_quotes(line, :all)

    cond do
      blank?(content) -> {[{:visible, line}], rest, state}
      CodeFence.indent_width(content) >= @indented_code -> {[{:uncertain, line}], rest, state}
      true -> step(line, rest, %{state | mode: :normal})
    end
  end

  defp step(line, rest, %{fence: %CodeFence{} = fence} = state) do
    if shallower?(fence, line),
      do: {[{:uncertain, line}], rest, %{state | fence: nil, mode: :uncertain_rest}},
      else: fence_line(line, rest, state, fence)
  end

  defp step(line, rest, state) do
    {depth, content} = CodeFence.strip_quotes(line, :all)
    block = block_text(content)

    cond do
      blank?(content) ->
        {[{:visible, line}], rest, %{state | blank_before: true, tick: nil}}

      fence = opening_fence(line) ->
        {code(fence, line), rest, %{state | fence: fence, blank_before: false, tick: nil}}

      state.blank_before and CodeFence.indent_width(content) >= @indented_code ->
        {[{:uncertain, line}], rest, %{state | mode: :indented, blank_before: false, tick: nil}}

      String.starts_with?(block, @comment_open) ->
        comment_start(line, rest, state, {depth, String.length(content) - String.length(block)})

      Regex.match?(@raw_html, block) or Regex.match?(@html_tag, block) ->
        html_start(line, rest, state, block)

      true ->
        inline(line, rest, state, content)
    end
  end

  defp fence_line(line, rest, state, fence) do
    case CodeFence.next(fence, line) do
      {:code, next} -> {code(fence, line), rest, %{state | fence: next, blank_before: false}}
      {:text, nil} -> step(line, rest, %{state | fence: nil})
    end
  end

  # 字下げして開いたコードブロック (リストの中かもしれない) の中に、開く行より浅い字下げの行があるか。
  # リストの中なら、画面ではリストとコードブロックがそこで終わり、後ろの読み方が変わる
  defp shallower?(%CodeFence{indent: indent}, line) do
    {_depth, content} = CodeFence.strip_quotes(line, :all)
    indent > 0 and not blank?(content) and CodeFence.indent_width(content) < indent
  end

  defp opening_fence(line) do
    case CodeFence.next(nil, line) do
      {:code, fence} -> fence
      {:text, nil} -> nil
    end
  end

  # コードブロックの行。4つ以上の字下げで開いたものは、見えるか分からない行にする
  defp code(fence, line), do: hidden(not CodeFence.indented?(fence), line)

  # コメントの塊の始まり。container は、始まった所の引用の深さと、`<!--` の前の幅 (リストの中なら、その字下げ)
  defp comment_start(line, rest, state, container) do
    state = %{state | blank_before: false, tick: nil}

    cond do
      String.contains?(line, @comment_close) -> {comment_end(line), rest, state}
      inside_until_close?(rest, container) -> {[], rest, %{state | mode: :comment}}
      true -> {[{:uncertain, line}], rest, %{state | mode: :uncertain_rest}}
    end
  end

  # `-->` のある行 (なければ本文の終わり) まで、どの行も、始まった所の引用とリストの中にあるか。
  # 引用の印が減った行と、字下げの浅い行は、引用やリストを終わらせる (空の行は、引用の外のときだけ続く)
  defp inside_until_close?([], _container), do: true

  defp inside_until_close?([line | rest], {depth, width} = container) do
    {line_depth, content} = CodeFence.strip_quotes(line, :all)

    inside =
      line_depth >= depth and
        ((blank?(content) and depth == 0) or CodeFence.indent_width(content) >= width)

    cond do
      not inside -> false
      String.contains?(line, @comment_close) -> true
      true -> inside_until_close?(rest, container)
    end
  end

  # コメントの塊の終わりの行。`-->` の後ろに文があれば、画面ではその文が出るので、見えるか分からない行にする
  defp comment_end(line) do
    after_close = line |> String.split(@comment_close) |> List.last() |> String.trim()
    if after_close == "", do: [], else: [{:uncertain, line}]
  end

  defp unclosed_comment?(line) do
    case :binary.match(line, @comment_open) do
      {at, _len} ->
        not String.contains?(binary_part(line, at, byte_size(line) - at), @comment_close)

      :nomatch ->
        false
    end
  end

  # HTML の塊 (<details> など) は空の行で、<pre> などは閉じるタグの行で終わる
  defp html_line(line, rest, %{mode: {:html, :blank}} = state) do
    if blank?(line),
      do: {[{:visible, line}], rest, %{state | mode: :normal, blank_before: true}},
      else: {[{:uncertain, line}], rest, state}
  end

  defp html_line(line, rest, %{mode: {:html, close}} = state) do
    state =
      if Regex.match?(close, line), do: %{state | mode: :normal, blank_before: false}, else: state

    {[{:uncertain, line}], rest, state}
  end

  defp html_start(line, rest, state, block) do
    state = %{state | blank_before: false, tick: nil}

    if unclosed_comment?(line),
      do: {[{:uncertain, line}], rest, %{state | mode: :uncertain_rest}},
      else: html_block(line, rest, state, block)
  end

  defp html_block(line, rest, state, block) do
    case Regex.run(@raw_html, block, capture: :all_but_first) do
      [tag] ->
        close = Regex.compile!("</#{tag}>", "i")
        mode = if Regex.match?(close, line), do: :normal, else: {:html, close}
        {[{:uncertain, line}], rest, %{state | mode: mode}}

      nil ->
        {[{:uncertain, line}], rest, %{state | mode: {:html, :blank}}}
    end
  end

  defp inline(line, rest, state, content) do
    {text, cr} = split_cr(line)
    tick = if block_start?(content), do: nil, else: state.tick
    state = %{state | blank_before: false}

    case Inline.scan(text, tick) do
      {:visible, kept, tick} -> {[{:visible, kept <> cr}], rest, %{state | tick: tick}}
      {:uncertain, tick} -> {[{:uncertain, line}], rest, %{state | tick: tick}}
      {:open, prefix, tail} -> open_comment(line, rest, state, {prefix, tail, cr})
    end
  end

  # 行の途中の `<!--` が、その行で閉じないとき。空の行までの後の行を見る
  defp open_comment(line, rest, state, {prefix, tail, cr}) do
    case find_close(rest, 0, false) do
      {:closed, index, false} ->
        {closing, rest} = consume(rest, index)
        {[{:visible, prefix <> cr}, {:uncertain, closing}], rest, %{state | tick: nil}}

      {:closed, index, true} ->
        {consumed, rest} = Enum.split(rest, index + 1)
        {Enum.map([line | consumed], &{:uncertain, &1}), rest, %{state | tick: nil}}

      :literal ->
        {[{:visible, prefix <> tail <> cr}], rest, %{state | tick: Inline.ticks(tail, nil)}}
    end
  end

  # 画面で隠れる間の行を外し、閉じる行を返す
  defp consume(rest, index) do
    {_hidden, [closing | rest]} = Enum.split(rest, index)
    {closing, rest}
  end

  # `-->` のある行を探す。空の行か、コードブロックを開く行 (段落が必ず終わる) で止める。
  # 途中に段落を終わらせるかもしれない行があったかも返す
  defp find_close([], _index, _block_seen), do: :literal

  defp find_close([line | rest], index, block_seen) do
    {_depth, content} = CodeFence.strip_quotes(line, :all)

    cond do
      blank?(content) or opening_fence(line) != nil ->
        :literal

      String.contains?(line, @comment_close) ->
        {:closed, index, block_seen or block_start?(content)}

      true ->
        find_close(rest, index + 1, block_seen or block_start?(content))
    end
  end

  defp block_start?(content), do: Regex.match?(@block_start, String.trim_leading(content))

  # リストの印を外した、行の中身
  defp block_text(content) do
    case Regex.run(@list_marker, content) do
      [marker] ->
        block_text(
          binary_part(content, byte_size(marker), byte_size(content) - byte_size(marker))
        )

      nil ->
        String.trim_leading(content)
    end
  end

  defp hidden(true, _line), do: []
  defp hidden(false, line), do: [{:uncertain, line}]

  defp blank?(line), do: String.trim(line) == ""

  defp split_cr(line) do
    if String.ends_with?(line, "\r"),
      do: {String.slice(line, 0..-2//1), "\r"},
      else: {line, ""}
  end
end
