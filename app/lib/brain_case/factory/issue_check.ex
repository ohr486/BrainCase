defmodule BrainCase.Factory.IssueCheck do
  @moduledoc """
  Issue の本文に、テンプレートの見出しと必須の欄がそろっているかを確かめる。

  CLI や API (`gh issue create` など) で作った Issue には、Issue フォームの必須が効かない
  (templates/issue/README.md)。欠けた Issue を見つけて知らせるための検査で、止めはしない。
  GitHub には通信しない。コメントとラベルは .github/scripts/report-issue-check.sh が付ける
  (.github/workflows/issue-check.yml)。

  どのテンプレートから作った Issue かは、テンプレートが自動で付けるラベル (type:*) で見分ける。

  公開の API (ソフトウェアアーキテクチャの ADR の決まり3): 工場の機能 (`BrainCase.Factory`) の外にある、
  工場の Mix のタスク (`mix brain_case.factory.*`) から呼ぶ。
  """

  alias BrainCase.Factory.IssueCheck.Template

  # Issue テンプレートを入れた #16 がマージされた時刻。これより前に作った Issue (#2、#7) は、
  # テンプレートがなかったので見ない (人が決めた)
  @checked_since ~U[2026-12-27 17:14:37Z]

  @type issue :: %{
          body: String.t() | nil,
          labels: [String.t()],
          created_at: DateTime.t()
        }

  @type problem ::
          {:no_template_label, [String.t()]}
          | {:many_template_labels, [String.t()]}
          | {:missing, String.t()}
          | {:empty, String.t()}

  @type result ::
          {:skipped, String.t()}
          | {:complete, Template.t()}
          | {:incomplete, Template.t() | nil, [problem(), ...]}

  @doc """
  Issue を確かめる。

  - `{:skipped, 理由}`: 見ない Issue
  - `{:complete, テンプレート}`: 必須の欄がすべて埋まっている
  - `{:incomplete, テンプレート, 欠け}`: 欠けがある。どのテンプレートか分からないときは nil
  """
  @spec check(issue(), [Template.t()]) :: result()
  def check(%{created_at: created_at} = issue, templates) do
    if DateTime.before?(created_at, @checked_since) do
      {:skipped,
       "Issue テンプレートを入れた #16 (#{DateTime.to_iso8601(@checked_since)}) より前に作られた Issue は見ない"}
    else
      check_template(issue, templates)
    end
  end

  defp check_template(issue, templates) do
    case Enum.filter(templates, &labeled_with?(issue, &1)) do
      [] ->
        {:incomplete, nil, [{:no_template_label, all_labels(templates)}]}

      [template] ->
        check_sections(issue, template)

      _many ->
        labels = Enum.filter(issue.labels, &(&1 in all_labels(templates)))
        {:incomplete, nil, [{:many_template_labels, Enum.sort(labels)}]}
    end
  end

  defp labeled_with?(issue, template), do: Enum.any?(template.labels, &(&1 in issue.labels))

  defp all_labels(templates),
    do: templates |> Enum.flat_map(& &1.labels) |> Enum.uniq() |> Enum.sort()

  defp check_sections(issue, template) do
    sections = sections(issue.body || "", template.headings)

    case Enum.flat_map(template.required, &section_problems(sections, &1)) do
      [] -> {:complete, template}
      problems -> {:incomplete, template, problems}
    end
  end

  defp section_problems(sections, heading) do
    case Map.fetch(sections, heading) do
      :error -> [{:missing, heading}]
      {:ok, lines} -> if blank?(lines), do: [{:empty, heading}], else: []
    end
  end

  # 本文を、テンプレートの見出し (### <見出し>) で欄に分ける。テンプレートにない ### の行は、欄の中身として扱う。
  # 同じ見出しが2つあれば、最初のものを使い、後ろのものの中身は捨てる。
  # コードブロック (```) の中の行も区別せずに見る。テンプレートの見出しは決まった日本語なので、たまたま一致することはまずない
  defp sections(body, headings) do
    {_current, sections} =
      body
      |> String.split(~r/\r?\n/)
      |> Enum.reduce({nil, %{}}, fn line, {current, sections} ->
        case heading(line, headings) do
          nil -> {current, append(sections, current, line)}
          name when is_map_key(sections, name) -> {:duplicate, sections}
          name -> {name, Map.put(sections, name, [])}
        end
      end)

    sections
  end

  defp heading(line, headings) do
    case Regex.run(~r/\A###\s+(.+?)\s*\z/u, line, capture: :all_but_first) do
      [name] -> if name in headings, do: name
      nil -> nil
    end
  end

  defp append(sections, current, line) when is_map_key(sections, current),
    do: Map.update!(sections, current, &[line | &1])

  defp append(sections, _current, _line), do: sections

  # 空の欄: 空白だけ、フォームが空の任意の欄に書く _No response_、中身のないチェックボックスだけ
  defp blank?(lines) do
    lines
    |> Enum.map(&String.trim/1)
    |> Enum.reject(&(&1 == ""))
    |> Enum.all?(&(&1 == "_No response_" or Regex.match?(~r/\A[-*]\s+\[[ xX]\]\z/, &1)))
  end
end
