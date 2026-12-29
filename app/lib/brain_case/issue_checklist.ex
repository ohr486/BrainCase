defmodule BrainCase.IssueChecklist do
  @moduledoc """
  完了で閉じた Issue に、埋めていないチェックボックスが残っていないかを確かめる。

  BrainCase では、Issue の終わりの条件と完了の定義のチェックボックスがすべて埋まっていることを、
  完了の条件にしている (templates/issue/README.md)。残っていれば、
  .github/scripts/report-issue-checklist.sh が Issue を開き直し、`needs:checklist` とコメントで知らせる。

  本文は誰でも書ける外からの入力なので、コメントには本文を写さず、行の番号だけを書く。
  """

  @marker "<!-- braincase:issue-checklist-check -->"
  @label "needs:checklist"

  @typedoc "確かめた結果"
  @type result :: {:skipped, String.t()} | :complete | {:incomplete, [pos_integer()]}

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

  @doc "埋めていないチェックボックスの行の番号 (1 から数える) を返す。コードブロックの中は数えない"
  @spec unchecked_lines(String.t() | nil) :: [pos_integer()]
  def unchecked_lines(nil), do: []

  def unchecked_lines(body) do
    body
    |> String.split(~r/\r?\n/)
    |> Enum.with_index(1)
    |> Enum.reduce({false, []}, &scan_line/2)
    |> elem(1)
    |> Enum.reverse()
  end

  @doc "結果から、コメントの文面を作る (見ない Issue には作らない)"
  @spec comment(:complete | {:incomplete, [pos_integer()]}) :: String.t()
  def comment(:complete) do
    """
    #{@marker}
    ### チェックボックスがすべて埋まりました

    終わりの条件と完了の定義のチェックボックスが、すべて埋まりました。
    """
  end

  def comment({:incomplete, lines}) do
    places = Enum.map_join(lines, "、", &"#{&1} 行目")

    """
    #{@marker}
    ### 埋めていないチェックボックスがあるため、開き直しました

    完了で閉じるには、終わりの条件と完了の定義のチェックボックスを、すべて埋める必要があります (templates/issue/README.md)。

    - 埋めていない場所: 本文の #{places}
    - 当てはまらない項目は、「→ 該当なし」と理由を書いて埋めてください
    - 埋めてから閉じ直すと、`#{@label}` のラベルが外れます
    - やめた Issue は、「Close as not planned」で閉じれば確かめません
    """
  end

  defp judge("closed", "completed", body) do
    case unchecked_lines(body) do
      [] -> :complete
      lines -> {:incomplete, lines}
    end
  end

  defp judge("closed", state_reason, _body),
    do: {:skipped, "完了ではない理由 (#{inspect(state_reason)}) で閉じた Issue"}

  defp judge(action, _state_reason, _body),
    do: {:skipped, "閉じたときのイベントではない (#{inspect(action)})"}

  # コードブロック (``` か ~~~) の中かどうかを持ち回り、外の行だけを調べる
  defp scan_line({line, number}, {in_code?, found}) do
    cond do
      Regex.match?(~r/^\s*(```|~~~)/, line) -> {not in_code?, found}
      in_code? -> {in_code?, found}
      Regex.match?(~r/^\s*[-*+] \[ \]/, line) -> {in_code?, [number | found]}
      true -> {in_code?, found}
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
