defmodule BrainCase.Factory.ChecklistFill do
  @moduledoc """
  工場の PR がマージされたときに、PR の本文で満たしたとした項目に当たる、Issue のチェックボックスを埋める (#54)。

  人がその PR を確かめて承認し、マージしたことを、確かめた印とみなす (templates/issue/README.md)。
  埋めるのはワークフロー (.github/workflows/factory-merged.yml) で、エージェントは Issue の本文を書き換えない。

  埋める決まり:

  - PR の本文で埋めてある (`[x]`) 項目のうち、文が Issue の埋めていない項目と同じものだけを埋める。
    PR の項目は、Issue の項目の文の後に「→」で根拠を続けてもよい (例: `- [x] 条件 → 満たした。テストで確かめた`)
  - 「→ 該当なし」と続けた項目は、Issue の行に「→ 該当なし (PR #番号 を参照)」を足して埋める
  - Issue の本文には、エージェントが書いた文 (根拠や該当なしの理由) を写さない。変えるのは `[ ]` を `[x]` にすることと、
    決まった言葉を足すことだけである。理由は PR に残る
  - 文が少しでも違う項目と、埋めていない (`[ ]`) 項目は残す。残りは人が確かめて埋める
  - どちらの本文も、コードブロックの中のチェックボックスは扱わない (BrainCase.Factory.CodeFence)
  - PR の本文で、下に字下げした `要確認:` の行 (例: `  - 要確認: テストを1つ消した`) がある `[x]` の項目は使わない。
    項目の下とは、次のチェックボックス、見出し、字下げのないほかのリストの項目の前まで (引用の中も同じ)。
    同じ文の項目が本文のほかの場所にあっても使わない。エージェントが、満たすか分からなくなったと知らせた項目なので、
    人が確かめてその行を消すか、`[ ]` に戻すまで埋めない。迷う場合は埋めない側に倒す (#91)
  - PR の本文の HTML のコメント (`<!-- -->`) の中の項目は使わない。画面に出ないので、人が承認のときに読めないため。
    閉じていないコメントは、本文の終わりまでをコメントとみなす (GitHub の画面と同じく、残りは出ない)

  公開の API (ソフトウェアアーキテクチャの ADR の決まり3): 工場の機能 (`BrainCase.Factory`) の外にある、
  工場の Mix のタスク (`mix brain_case.factory.*`) から呼ぶ。
  """

  alias BrainCase.Factory.CodeFence
  alias BrainCase.Factory.IssueChecklist

  @marker "<!-- braincase:factory-checklist -->"

  # チェックボックスの行: 字下げと引用 (>) の後に、記号 (- * +) か番号 (1. か 1)) のリストと、[ ] か [x]。
  # 書き方は BrainCase.Factory.IssueChecklist の数え方とそろえる
  @checkbox ~r/^(\s*(?:>\s*)*(?:[-*+]|\d+[.)]) )\[([ xX])\](.*)$/
  @arrow "→"
  @not_applicable "該当なし"
  # 「→」の後が「該当なし」で、その後が区切り (: か ： か空白) か行の終わりのとき (「該当なしではない」などは当てない)
  @not_applicable_reason ~r/^\s*該当なし(?:[:：\s]|$)/u
  # HTML のコメント。閉じていなければ、本文の終わりまで
  @html_comment ~r/<!--.*?(?:-->|\z)/s
  # 項目の下に字下げして書く、満たすか分からないことを知らせる行 (例: `  - 要確認: 理由`)
  # (引用の印 (>) を外した後の行で見る)
  # 書き方の揺れ (強調の ** や、コロンの前の空白、コロンがないもの) も拾う (埋めない側に倒す)
  @needs_check ~r/^\s+(?:[-*+]|\d+[.)])\s+[*_~]*要確認/u
  @quote ~r/^\s*(?:>\s?)+/
  # 項目の下の塊を終わらせる行: 見出しと、字下げのない (チェックボックスではない) リストの項目。
  # 段落 (根拠の続きの文など) では終わらせない。迷う場合は、要確認を前の項目に効かせる (埋めない側に倒す)
  @block_end ~r/^(?:\#{1,6}\s|(?:[-*+]|\d+[.)])\s)/

  @typedoc "埋めた結果。body は埋めた後の Issue の本文"
  @type result :: %{
          body: String.t(),
          pr: pos_integer(),
          filled: non_neg_integer(),
          not_applicable: non_neg_integer(),
          remaining: non_neg_integer()
        }

  @doc "工場が付けたコメントを見つけるための印 (HTML のコメントなので、画面には出ない)"
  @spec marker() :: String.t()
  def marker, do: @marker

  @doc """
  PR のイベント (pull_request の closed) と Issue (REST API の形) の JSON を読み、
  PR がマージされていれば、Issue のチェックボックスを埋める。
  """
  @spec run(String.t(), String.t()) ::
          {:ok, {:filled, result()} | {:skipped, String.t()}} | {:error, String.t()}
  def run(event_json, issue_json) do
    with {:ok, event} <- decode(event_json, "PR のイベント"),
         {:ok, pull} <- fetch_pull_request(event),
         {:ok, number} <- fetch_number(pull),
         {:ok, pr_body} <- fetch_body(pull, "pull_request.body"),
         {:ok, issue} <- decode(issue_json, "Issue"),
         {:ok, issue_body} <- fetch_body(issue, "issue.body") do
      if pull["merged"] == true,
        do: {:ok, {:filled, fill(issue_body, pr_body, number)}},
        else: {:ok, {:skipped, "マージされていない PR"}}
    end
  end

  @doc "PR の本文で満たしたとした項目に当たる、Issue のチェックボックスを埋める"
  @spec fill(String.t() | nil, String.t() | nil, pos_integer()) :: result()
  def fill(issue_body, pr_body, pr) do
    claims = claims(pr_body || "")

    {lines, {_fence, filled, not_applicable}} =
      (issue_body || "")
      |> String.split("\n")
      |> Enum.map_reduce({nil, 0, 0}, &fill_line(&1, &2, claims, pr))

    body = Enum.join(lines, "\n")

    %{
      body: body,
      pr: pr,
      filled: filled,
      not_applicable: not_applicable,
      remaining: remaining(body)
    }
  end

  @doc "結果から、Issue に付けるコメントの文面を作る (埋めた数と残りの数。人の手間を数えるために残す)"
  @spec comment(result()) :: String.t()
  def comment(%{pr: pr, filled: filled, not_applicable: not_applicable, remaining: remaining}) do
    """
    #{@marker}
    ### 工場がチェックボックスを埋めました

    PR ##{pr} がマージされたので、PR の本文で満たしたとした項目のうち、文がこの Issue の項目と同じものを埋めました。人がその PR を確かめて承認し、マージしたことを、確かめた印とみなします (templates/issue/README.md)。

    - 埋めた項目: #{filled} (うち該当なし: #{not_applicable})
    - 残りの項目: #{remaining}
    - #{next_step(remaining)}
    """
  end

  defp next_step(0), do: "すべて埋まったので、Issue を完了で閉じました"

  defp next_step(_remaining),
    do: "残りの項目を確かめて埋め、完了で閉じてください。当てはまらない項目は、「→ 該当なし」と理由を書いて埋めてください"

  # Issue の1行: コードブロックの外の、埋めていない項目で、PR が満たしたとしたものだけを埋める
  defp fill_line(line, {fence, filled, not_applicable}, claims, pr) do
    case CodeFence.next(fence, line) do
      {:code, fence} ->
        {line, {fence, filled, not_applicable}}

      {:text, fence} ->
        case fill_item(line, claims, pr) do
          {:done, new_line} -> {new_line, {fence, filled + 1, not_applicable}}
          {:not_applicable, new_line} -> {new_line, {fence, filled + 1, not_applicable + 1}}
          :keep -> {line, {fence, filled, not_applicable}}
        end
    end
  end

  defp fill_item(line, claims, pr) do
    {content, cr} = split_cr(line)

    with [_all, prefix, " ", rest] <- Regex.run(@checkbox, content),
         text when text != "" <- String.trim(rest),
         kind when kind != nil <- Enum.find_value(claims, &classify(text, &1)) do
      {kind, prefix <> "[x] " <> text <> suffix(kind, pr) <> cr}
    else
      _other -> :keep
    end
  end

  defp suffix(:done, _pr), do: ""
  defp suffix(:not_applicable, pr), do: " #{@arrow} #{@not_applicable} (PR ##{pr} を参照)"

  # PR の項目 (claim) が、Issue の項目 (text) を満たしたとしているか。満たしたなら :done か :not_applicable
  defp classify(text, text), do: :done

  defp classify(text, claim) do
    with true <- String.starts_with?(claim, text),
         rest = claim |> binary_part(byte_size(text), byte_size(claim) - byte_size(text)),
         @arrow <> reason <- String.trim_leading(rest) do
      if Regex.match?(@not_applicable_reason, reason),
        do: :not_applicable,
        else: :done
    else
      _other -> nil
    end
  end

  # PR の本文で埋めてある項目の文 (コードブロックと HTML のコメントの外のもの)。
  # コメントは先に消す。消して行がつながっても、文が Issue の項目と変わるだけなので、埋める項目は増えない
  defp claims(body) do
    @html_comment
    |> Regex.replace(body, "")
    |> String.split("\n")
    |> Enum.reduce({nil, []}, fn line, {fence, acc} ->
      case CodeFence.next(fence, line) do
        {:code, fence} -> {fence, acc}
        {:text, fence} -> {fence, claim_line(line, acc)}
      end
    end)
    |> elem(1)
    |> usable_claims()
  end

  # 要確認の行が付いた項目と同じ文の項目は、本文のほかの場所にあっても使わない (埋めない側に倒す)。
  # 比べるのは「→」より前の項目の文なので、根拠や該当なしの書き方が違う写しも使わない
  defp usable_claims(acc) do
    blocked = for {:blocked, text} <- acc, into: MapSet.new(), do: item_text(text)

    for {:claim, text, _top} <- Enum.reverse(acc),
        not MapSet.member?(blocked, item_text(text)),
        do: text
  end

  defp item_text(claim), do: claim |> String.split(@arrow, parts: 2) |> hd() |> String.trim()

  # 行を、項目 ({:claim, 文, 字下げなしか} か、埋めていない項目の {:item, 字下げなしか}) として積む。
  # 要確認の行は、上の項目 (間に根拠の行や段落があってもよい) を使わない印にする。
  # 上の項目が字下げした (入れ子の) 項目なら、その上の字下げのない項目まで使わない印にする (埋めない側に倒す)
  defp claim_line(line, acc) do
    {content, _cr} = split_cr(line)
    unquoted = Regex.replace(@quote, content, "")

    cond do
      Regex.match?(@needs_check, unquoted) -> mark_needs_check(acc)
      Regex.match?(@checkbox, content) -> [checked_item(content, top?(unquoted)) | acc]
      # 見出しか、ほかのリストの項目で、項目の下の塊は終わる。その後の要確認の行は、前の項目に効かない
      Regex.match?(@block_end, unquoted) -> [:other | acc]
      true -> acc
    end
  end

  defp top?(unquoted), do: not String.match?(unquoted, ~r/^\s/)

  defp mark_needs_check([{:claim, text, true} | rest]), do: [{:blocked, text} | rest]

  defp mark_needs_check([{:claim, text, false} | rest]),
    do: [{:blocked, text} | mark_needs_check(rest)]

  defp mark_needs_check([{:blocked, _text} = head | rest]), do: [head | mark_needs_check(rest)]
  defp mark_needs_check([{:item, false} = head | rest]), do: [head | mark_needs_check(rest)]
  defp mark_needs_check(acc), do: acc

  defp checked_item(content, top) do
    case checked_text(content) do
      nil -> {:item, top}
      text -> {:claim, text, top}
    end
  end

  defp checked_text(line) do
    {content, _cr} = split_cr(line)

    case Regex.run(@checkbox, content) do
      [_all, _prefix, mark, rest] when mark in ["x", "X"] -> String.trim(rest)
      _other -> nil
    end
  end

  # 行の終わりの CR (本文が CRLF のとき) を分けて、埋めた後の行に戻す
  defp split_cr(line) do
    if String.ends_with?(line, "\r"),
      do: {String.slice(line, 0..-2//1), "\r"},
      else: {line, ""}
  end

  defp remaining(body) do
    body |> IssueChecklist.unchecked() |> Enum.map(&elem(&1, 1)) |> Enum.sum()
  end

  defp decode(json, name) do
    case JSON.decode(json) do
      {:ok, value} when is_map(value) -> {:ok, value}
      {:ok, _other} -> {:error, "#{name}が JSON のオブジェクトではない"}
      {:error, reason} -> {:error, "#{name}が JSON として読めない (#{inspect(reason)})"}
    end
  end

  defp fetch_pull_request(%{"pull_request" => pull}) when is_map(pull), do: {:ok, pull}

  defp fetch_pull_request(_event),
    do: {:error, "イベントに pull_request がない (pull_request のイベントではない)"}

  defp fetch_number(%{"number" => number}) when is_integer(number) and number > 0,
    do: {:ok, number}

  defp fetch_number(_pull), do: {:error, "pull_request.number が正の整数ではない"}

  defp fetch_body(%{"body" => body}, _name) when is_binary(body) or is_nil(body), do: {:ok, body}
  defp fetch_body(_map, name), do: {:error, "#{name} が文字列でも null でもない"}
end
