defmodule BrainCase.Factory.MarkdownText do
  @moduledoc """
  Markdown の本文から、画面に地の文として出る行 (HTML のコメントとコードブロックの外の行) を取り出す。
  見え方は画面とほぼ同じで、次の1つだけ違う (下の決まり)。

  PR の本文の、満たしたとした項目 (`BrainCase.Factory.ChecklistFill`) と、つなぐ Issue の行
  (`BrainCase.Factory.LinkedIssue`) を、人がマージの前に画面で読むのと同じ見え方で読むため、ここの1か所に置く (#203)。

  - HTML のコメント (`<!-- -->`) は、画面に出ないので外す。閉じていないコメントは、本文の終わりまでをコメントとみなす
    (GitHub の画面と同じく、残りは出ない)。コメントは先に消すので、消した前後の行がつながることがある。
    コードブロックやインラインのコードの中の `<!--` も、コメントの始まりとみなす (画面では、その後も見える)。
    外れた行は使わない側に倒れる (埋めない、つながない) ので、誤って埋めることはない。直すと ChecklistFill の振る舞いも変わる
  - コードブロックの中の行は、例として書いたものなので外す (見分け方は `BrainCase.Factory.CodeFence`)

  工場の機能 (`BrainCase.Factory`) の中からだけ呼ぶ (公開の API ではない)。
  """

  alias BrainCase.Factory.CodeFence

  # HTML のコメント。閉じていなければ、本文の終わりまで
  @html_comment ~r/<!--.*?(?:-->|\z)/s

  @doc """
  本文から、HTML のコメントとコードブロックの外の行を、元の順で返す。行の終わりの CR は残す。

      iex> BrainCase.Factory.MarkdownText.text_lines("a\\n```\\nb\\n```\\nc<!-- d -->\\ne")
      ["a", "c", "e"]
  """
  @spec text_lines(String.t()) :: [String.t()]
  def text_lines(body) do
    @html_comment
    |> Regex.replace(body, "")
    |> String.split("\n")
    |> Enum.reduce({nil, []}, fn line, {fence, acc} ->
      case CodeFence.next(fence, line) do
        {:code, fence} -> {fence, acc}
        {:text, fence} -> {fence, [line | acc]}
      end
    end)
    |> elem(1)
    |> Enum.reverse()
  end
end
