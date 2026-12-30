defmodule BrainCase.Factory.IssueCheck.Comment do
  @moduledoc """
  欠けた Issue に付けるコメントの文面を作る。

  コメントは Issue ごとに1つだけ使い回す (確かめるたびに増やさない)。
  .github/scripts/report-issue-check.sh が、印 (marker/0) で前のコメントを探して書き換える。
  文面には、テンプレートの見出しとラベルだけを書き、Issue の本文は写さない。

  公開の API (ソフトウェアアーキテクチャの ADR の決まり3): 工場の機能 (`BrainCase.Factory`) の外にある、
  工場の Mix のタスク (`mix brain_case.factory.*`) から呼ぶ。
  """

  alias BrainCase.Factory.IssueCheck
  alias BrainCase.Factory.IssueCheck.Template

  @marker "<!-- braincase:issue-template-check -->"

  @doc "前のコメントを見つけるための印 (HTML のコメントなので、画面には出ない)"
  @spec marker() :: String.t()
  def marker, do: @marker

  @doc "確かめた結果から、コメントの文面を作る (見ない Issue には作らない)"
  @spec render(
          {:complete, Template.t()}
          | {:incomplete, Template.t() | nil, [IssueCheck.problem()]}
        ) ::
          String.t()
  def render({:complete, template}) do
    """
    #{@marker}
    ### Issue のテンプレートの見出しと必須の欄がそろいました

    テンプレート (#{template_path(template)}) の必須の欄が、すべて埋まりました。
    """
  end

  def render({:incomplete, template, problems}) do
    """
    #{@marker}
    ### Issue のテンプレートの見出しか必須の欄が欠けています

    #{intro(template)}

    #{Enum.map_join(problems, "\n", &"- #{describe(&1)}")}

    CLI や API (`gh issue create` など) で作った Issue には、フォームの必須が効きません。フォームと同じ見出し (`### 見出し`) で本文を書き、必須の欄を埋めてください。直すと、もう一度確かめて、このコメントを書き換えます。書き方は templates/issue/README.md にあります。
    """
  end

  # 書き込みの権限のない人が API や CLI で作った Issue では、指定したラベルが捨てられ、後から付けることもできない。
  # フォームから作れば、テンプレートのラベルは権限がなくても付く
  defp intro(nil),
    do:
      "どのテンプレートから作った Issue かが分からないため、確かめられません。" <>
        "ラベルを付けられない場合は、フォーム (New issue からテンプレートを選ぶ) で作り直すか、メンテナーにラベルを付けるよう頼んでください。"

  defp intro(template),
    do: "この Issue は、テンプレート (#{template_path(template)}) の次の欄が欠けています。"

  defp template_path(%Template{file: file}), do: "`.github/ISSUE_TEMPLATE/#{file}`"

  defp describe({:missing, heading}), do: "「#{heading}」の見出しがない"
  defp describe({:empty, heading}), do: "「#{heading}」が空"

  defp describe({:no_template_label, labels}),
    do: "種類のラベル (#{code_list(labels)} のどれか) がない"

  defp describe({:many_template_labels, labels}),
    do: "種類のラベルが2つ以上ある (#{code_list(labels)})。1つにする"

  defp code_list(labels), do: Enum.map_join(labels, "、", &"`#{&1}`")
end
