defmodule BrainCase.Factory.MarkdownText do
  @moduledoc """
  Markdown の本文から、画面に地の文として出る行 (HTML のコメントとコードブロックの外の行) を取り出す。
  見え方は画面とほぼ同じだが、下の決まりのとおり、違うところがある。

  PR の本文の、満たしたとした項目 (`BrainCase.Factory.ChecklistFill`) と、つなぐ Issue の行
  (`BrainCase.Factory.LinkedIssue`) を、人がマージの前に画面で読むのとほぼ同じ見え方で読むため、ここの1か所に置く (#203)。

  - HTML のコメント (`<!-- -->`) は、画面に出ないので外す。閉じていないコメントは、本文の終わりまでをコメントとみなす
    (行の頭の `<!--` なら、GitHub の画面と同じく残りは出ない)。コメントは先に消すので、消した前後の行がつながることがある
  - コードブロックの中の行は、例として書いたものなので外す (見分け方は `BrainCase.Factory.CodeFence`)

  画面と違うところ (直すと、ChecklistFill と LinkedIssue の振る舞いも変わる。CodeFence を直すと IssueChecklist も):

  - コメントは、正規表現で、コードブロックや段落を見分ける前に消す。そのため、次の `<!--` もコメントの始まりとみなし、
    後ろの最初の `-->` (なければ本文の終わり) までを消す。画面では、どれも文として見える
    - コードブロックやインラインのコードの中の `<!--`
    - 行の途中の `<!--` で、画面では同じ段落の中で閉じていないもの (`-->` が後の段落やリストの項目にあるときも、
      画面では閉じず、間の行も見える)

    そのため、画面に見える行を外すことも、画面ではコードブロックの中の行を地の文として残すこともある
    (`-->` が画面ではコードブロックの中にあると、コードブロックの開きの行が消える)。ほかに、`<!-->` のような
    短い形の扱いも違う (画面では、そこで閉じたコメント。ここでは、後ろの最初の `-->` までを消す) など
  - コードブロックの見分け方は `CodeFence` のとおりで、画面と違うことがある (引用の中のコードブロック、字下げの
    コードブロック、4つ以上の印で開いたコードブロックなど)
  - コメントとコードブロックの、どちらの違いも、使わない側に倒れるとは限らない。外した行が、要確認の行や2つ目の `Issue:` の行なら埋めたりつないだりし、
    地の文として残した行が項目や `Issue:` の行でも、埋めたりつないだりする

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
