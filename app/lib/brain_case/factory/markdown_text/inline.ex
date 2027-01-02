defmodule BrainCase.Factory.MarkdownText.Inline do
  @moduledoc """
  段落の1行から、行の途中の HTML のコメントを外す (`BrainCase.Factory.MarkdownText` の一部。#205)。

  - インラインのコード (同じ数の ` で囲んだところ) の中の `<!--` は、コメントにしない
  - `<!-->` と `<!--->` は、そこで閉じたコメントとみなす (GitHub の画面と同じ)
  - インラインのコードは、段落の中で行をまたぐことがある。閉じていない ` の数 (tick) を、次の行に渡す

  工場の機能 (`BrainCase.Factory`) の中からだけ呼ぶ (公開の API ではない)。
  """

  @token ~r/`+|<!--/
  @ticks ~r/`+/

  @typedoc "閉じていないインラインのコードの ` の数。閉じていれば nil"
  @type tick :: pos_integer() | nil

  @doc """
  行から、同じ行で閉じるコメントを外す。`tick` は、前の行から続くインラインのコード。

  - `{:visible, 外した後の行, tick}`
  - `{:uncertain, tick}`: インラインのコードが続いているかもしれず、`<!--` がコメントか決められない
  - `{:open, コメントの前までの文, <!-- からの残り}`: コメントがこの行で閉じない
  """
  @spec scan(String.t(), tick()) ::
          {:visible, String.t(), tick()} | {:uncertain, tick()} | {:open, String.t(), String.t()}
  def scan(text, tick) do
    if tick != nil and String.contains?(text, "<!--"),
      do: {:uncertain, ticks(text, tick)},
      else: walk(text, tokens(text), {0, []}, {tick, nil})
  end

  @doc "行の ` の並びを組にして、行の終わりで閉じていないインラインのコードの ` の数を返す"
  @spec ticks(String.t(), tick()) :: tick()
  def ticks(text, tick) do
    @ticks
    |> Regex.scan(text)
    |> Enum.reduce(tick, fn [run], open -> pair(open, String.length(run)) end)
  end

  defp tokens(text) do
    for [{pos, len}] <- Regex.scan(@token, text, return: :index), do: {pos, len}
  end

  # cursor より前は、外したコメントの中。open_pos は、この行で開いたインラインのコードの位置
  defp walk(text, [], {cursor, kept}, {open, open_pos}) do
    rest = binary_part(text, cursor, byte_size(text) - cursor)

    if open_pos != nil and
         String.contains?(binary_part(text, open_pos, byte_size(text) - open_pos), "<!--"),
       do: {:uncertain, open},
       else: {:visible, IO.iodata_to_binary(Enum.reverse([rest | kept])), open}
  end

  defp walk(text, [{pos, _len} | tokens], acc, open) when pos < elem(acc, 0),
    do: walk(text, tokens, acc, open)

  defp walk(text, [{pos, len} | tokens], acc, {open, open_pos}) do
    case binary_part(text, pos, len) do
      "<!--" when open != nil -> walk(text, tokens, acc, {open, open_pos})
      "<!--" -> comment(text, pos, tokens, acc)
      _ticks -> walk(text, tokens, acc, tick(open, open_pos, len, pos))
    end
  end

  defp comment(text, pos, tokens, {cursor, kept}) do
    kept = [binary_part(text, cursor, pos - cursor) | kept]

    case comment_end(text, pos) do
      nil ->
        {:open, IO.iodata_to_binary(Enum.reverse(kept)),
         binary_part(text, pos, byte_size(text) - pos)}

      close ->
        walk(text, tokens, {close, kept}, {nil, nil})
    end
  end

  defp comment_end(text, pos) do
    rest = binary_part(text, pos, byte_size(text) - pos)

    cond do
      String.starts_with?(rest, "<!-->") -> pos + 5
      String.starts_with?(rest, "<!--->") -> pos + 6
      true -> find_close(text, pos + 4)
    end
  end

  defp find_close(text, from) do
    case :binary.match(text, "-->", scope: {from, byte_size(text) - from}) do
      {at, 3} -> at + 3
      :nomatch -> nil
    end
  end

  defp tick(nil, _open_pos, len, pos), do: {len, pos}
  defp tick(open, _open_pos, open, _pos), do: {nil, nil}
  defp tick(open, open_pos, _len, _pos), do: {open, open_pos}

  defp pair(nil, len), do: len
  defp pair(open, open), do: nil
  defp pair(open, _len), do: open
end
