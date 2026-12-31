defmodule BrainCase.Factory.IssueCheck.Worker do
  @moduledoc """
  Issue の本文の「担い手」の欄から、担い手のラベル (`worker:*`) を読む。

  担い手は、その Issue を誰がやるか (工場、手元のエージェント、人) である。工場に任せられるかの基準と、
  `factory:ready` を付けてよい Issue は、templates/issue/README.md の「担い手」にある (#115)。

  Issue テンプレートの「担い手」の欄は dropdown で、選択肢の文にラベルを括弧で書く
  (例: `工場 (worker:factory)`)。GitHub はフォームから作った本文に、選んだ選択肢の文をそのまま書く。
  本文は誰でも書ける外からの入力なので、決まったラベル (labels/0) のほかは読まない
  (リポジトリにないラベルを付けようとして、ワークフローが失敗しないように)。

  ラベルの付け外しは .github/scripts/report-issue-check.sh が行う。

  公開の API (ソフトウェアアーキテクチャの ADR の決まり3): 工場の機能 (`BrainCase.Factory`) の外にある、
  工場の Mix のタスク (`mix brain_case.factory.*`) から呼ぶ。
  """

  alias BrainCase.Factory.IssueCheck.Issue
  alias BrainCase.Factory.IssueCheck.Sections
  alias BrainCase.Factory.IssueCheck.Template

  @heading "担い手"
  @labels ["worker:factory", "worker:local-agent", "worker:human"]

  @doc "担い手の欄の見出し"
  @spec heading() :: String.t()
  def heading, do: @heading

  @doc "担い手のラベル (templates/labels/labels.json の worker:* とそろえる)"
  @spec labels() :: [String.t()]
  def labels, do: @labels

  @doc """
  本文の「担い手」の欄から、担い手のラベルを読む。

  欄の中で、行の終わりに括弧で決まったラベルを書いた最初の行を使う。
  テンプレートが分からない (nil) か、テンプレートに担い手の欄がないか、欄がないか、
  決まったラベルが書かれていなければ nil を返す (ラベルを付け外ししない)。
  """
  @spec label(Issue.t(), Template.t() | nil) :: String.t() | nil
  def label(%Issue{}, nil), do: nil

  def label(%Issue{body: body}, %Template{headings: headings}) do
    if @heading in headings do
      (body || "")
      |> Sections.split(headings)
      |> Map.get(@heading, [])
      |> Enum.find_value(&label_in_line/1)
    end
  end

  defp label_in_line(line) do
    case Regex.run(~r/\((worker:[a-z]+(?:-[a-z]+)*)\)\s*\z/u, line, capture: :all_but_first) do
      [label] -> if label in @labels, do: label
      nil -> nil
    end
  end
end
