defmodule BrainCase.Factory.IssueChecklist do
  @moduledoc """
  完了で閉じた Issue に、埋めていないチェックボックスが残っていないかを確かめる。

  BrainCase では、Issue の終わりの条件と完了の定義のチェックボックスがすべて埋まっていることを、
  完了の条件にしている (templates/issue/README.md)。残っていれば、
  .github/scripts/report-issue-checklist.sh が Issue を開き直し、`needs:checklist` とコメントで知らせる。

  本文は誰でも書ける外からの入力なので、コメントには本文を写さない。どこを埋めればよいかが分かるよう、
  見出しだけを、コードの書式 (バッククォート) で囲み、長さを切って書く (コードの中では、メンションやリンクが働かない)。

  公開の API (ソフトウェアアーキテクチャの ADR の決まり3): 工場の機能 (`BrainCase.Factory`) の外にある、
  工場の Mix のタスク (`mix brain_case.factory.*`) から呼ぶ。
  """

  alias BrainCase.Factory.CodeFence

  @marker "<!-- braincase:issue-checklist-check -->"
  @label "needs:checklist"
  @max_heading 30

  # チェックボックスの行: 字下げと引用 (>) の後に、記号 (- * +) か番号 (1. か 1)) のリストと [ ]
  @unchecked ~r/^\s*(?:>\s*)*(?:[-*+]|\d+[.)]) \[ \]/
  @heading ~r/^\s{0,3}\#{1,6}\s+(.*?)\s*\#*\s*$/

  @typedoc "見出し (見出しの前なら nil) と、その下の埋めていないチェックボックスの数"
  @type section :: {String.t() | nil, pos_integer()}

  @typedoc "確かめた結果"
  @type result :: {:skipped, String.t()} | :complete | {:incomplete, [section()]}

  @doc "前のコメントを見つけるための印 (HTML のコメントなので、画面には出ない)"
  @spec marker() :: String.t()
  def marker, do: @marker

  @doc "issues のイベントの JSON を読み、完了で閉じた Issue のチェックボックスを確かめる"
  @spec check(String.t()) :: {:ok, result()} | {:error, String.t()}
  def check(json) do
    with {:ok, event} <- decode(json),
         {:ok, issue} <- fetch_issue(event),
         {:ok, body} <- fetch_body(issue) do
      {:ok, judge(event["action"], issue["state_reason"], body)}
    end
  end

  @doc "見出しごとに、埋めていないチェックボックスの数を返す (本文の順)。コードブロックの中は数えない"
  @spec unchecked(String.t() | nil) :: [section()]
  def unchecked(nil), do: []

  def unchecked(body) do
    body
    |> String.split(~r/\r?\n/)
    |> Enum.reduce(%{fence: nil, heading: nil, found: []}, &scan_line/2)
    |> Map.fetch!(:found)
    |> Enum.reverse()
    |> Enum.chunk_by(& &1)
    |> Enum.map(fn [heading | _] = same -> {heading, length(same)} end)
  end

  @doc "結果から、コメントの文面を作る (見ない Issue には作らない)"
  @spec comment(:complete | {:incomplete, [section()]}) :: String.t()
  def comment(:complete) do
    """
    #{@marker}
    ### チェックボックスがすべて埋まりました

    終わりの条件と完了の定義のチェックボックスが、すべて埋まりました。
    """
  end

  def comment({:incomplete, sections}) do
    places = Enum.map_join(sections, "\n", &"  - #{place(&1)}")

    """
    #{@marker}
    ### 埋めていないチェックボックスがあるため、開き直しました

    完了で閉じるには、終わりの条件と完了の定義のチェックボックスを、すべて埋める必要があります (templates/issue/README.md)。

    - 埋めていない場所:
    #{places}
    - 当てはまらない項目は、「→ 該当なし」と理由を書いて埋めてください
    - 埋めてから閉じ直すと、`#{@label}` のラベルが外れます
    - やめた Issue は、「Close as not planned」で閉じれば確かめません
    """
  end

  defp place({nil, count}), do: "見出しの前に #{count} つ"
  defp place({heading, count}), do: "`#{safe_heading(heading)}` に #{count} つ"

  # バッククォートを外して、コードの書式から抜け出せないようにし、長い見出しは切る
  defp safe_heading(heading) do
    text = heading |> String.replace("`", "") |> String.trim()

    if String.length(text) > @max_heading,
      do: String.slice(text, 0, @max_heading - 1) <> "…",
      else: text
  end

  defp judge("closed", "completed", body) do
    case unchecked(body) do
      [] -> :complete
      sections -> {:incomplete, sections}
    end
  end

  defp judge("closed", state_reason, _body),
    do: {:skipped, "完了ではない理由 (#{inspect(state_reason)}) で閉じた Issue"}

  defp judge(action, _state_reason, _body),
    do: {:skipped, "閉じたときのイベントではない (#{inspect(action)})"}

  # コードブロックの状態 (BrainCase.Factory.CodeFence) と、今の見出しを持ち回り、コードブロックの外の行だけを調べる
  defp scan_line(line, state) do
    case CodeFence.next(state.fence, line) do
      {:code, fence} -> %{state | fence: fence}
      {:text, fence} -> scan_text(line, %{state | fence: fence})
    end
  end

  defp scan_text(line, state) do
    cond do
      match = Regex.run(@heading, line, capture: :all_but_first) -> %{state | heading: hd(match)}
      Regex.match?(@unchecked, line) -> %{state | found: [state.heading | state.found]}
      true -> state
    end
  end

  defp decode(json) do
    case JSON.decode(json) do
      {:ok, event} when is_map(event) -> {:ok, event}
      {:ok, _other} -> {:error, "イベントが JSON のオブジェクトではない"}
      {:error, reason} -> {:error, "イベントが JSON として読めない (#{inspect(reason)})"}
    end
  end

  defp fetch_issue(%{"issue" => issue}) when is_map(issue), do: {:ok, issue}
  defp fetch_issue(_event), do: {:error, "イベントに issue がない (issues のイベントではない)"}

  defp fetch_body(%{"body" => body}) when is_binary(body) or is_nil(body), do: {:ok, body}
  defp fetch_body(_issue), do: {:error, "issue.body が文字列でも null でもない"}
end
