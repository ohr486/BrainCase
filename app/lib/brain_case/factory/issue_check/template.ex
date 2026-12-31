defmodule BrainCase.Factory.IssueCheck.Template do
  @moduledoc """
  Issue テンプレート (GitHub の Issue フォームの YAML) から、見出しと必須の欄を読む。

  正本は templates/issue/、BrainCase 自身の写しは .github/ISSUE_TEMPLATE/。
  見出しはフォームの欄の `attributes.label` で、GitHub はフォームから作った本文に
  `### <見出し>` として書く。必須の欄は `validations.required: true` の欄。

  ここには、読んだ YAML (map) からテンプレートを作る判断だけを置く。ファイルを読むことは、
  外側の部品 `BrainCase.Factory.IssueCheck.TemplateDir` が行う (ソフトウェアアーキテクチャの ADR の決まり4と5。#103)。

  公開の API (ソフトウェアアーキテクチャの ADR の決まり3): 工場の機能 (`BrainCase.Factory`) の外にある、
  工場の Mix のタスク (`mix brain_case.factory.*`) から呼ぶ。
  """

  @enforce_keys [:file, :labels, :required, :headings]
  defstruct [:file, :labels, :required, :headings]

  @typedoc """
  - file: テンプレートのファイル名 (task.yml など)
  - labels: テンプレートが自動で付けるラベル。どのテンプレートから作った Issue かを、このラベルで見分ける
  - required: 必須の欄の見出し (フォームの順)
  - headings: すべての欄の見出し (フォームの順)。本文を欄に分けるときの区切りに使う
  """
  @type t :: %__MODULE__{
          file: String.t(),
          labels: [String.t()],
          required: [String.t()],
          headings: [String.t()]
        }

  # 本文に見出しとして出る欄の種類 (markdown は説明の文で、本文に出ない)
  @field_types ["textarea", "input", "dropdown", "checkboxes"]

  @doc "YAML を読んだ結果 (map) から、テンプレートを作る。file はエラーの文に使う"
  @spec from_map(term(), String.t()) :: {:ok, t()} | {:error, String.t()}
  def from_map(%{"labels" => labels, "body" => body}, file)
      when is_list(labels) and is_list(body) do
    fields = Enum.filter(body, &field?/1)

    if Enum.all?(fields, &has_label?/1) and Enum.all?(labels, &is_binary/1) do
      {:ok,
       %__MODULE__{
         file: file,
         labels: labels,
         required: fields |> Enum.filter(&required?/1) |> Enum.map(&label/1),
         headings: Enum.map(fields, &label/1)
       }}
    else
      {:error, "#{file}: 見出し (attributes.label) のない欄か、文字列でないラベルがある"}
    end
  end

  def from_map(_yaml, file), do: {:error, "#{file}: labels と body (どちらもリスト) がない"}

  defp field?(%{"type" => type}), do: type in @field_types
  defp field?(_item), do: false

  defp has_label?(field), do: is_binary(label(field)) and label(field) != ""

  defp label(field), do: get_in(field, ["attributes", "label"])

  defp required?(field), do: get_in(field, ["validations", "required"]) == true
end
