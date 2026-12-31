defmodule BrainCase.Factory.IssueCheck.TemplateDir do
  @moduledoc """
  Issue テンプレートのディレクトリから、テンプレートのファイル (YAML) を読む。

  読んだ YAML からテンプレートを作る判断は `BrainCase.Factory.IssueCheck.Template.from_map/2` にある。

  外側の部品 (ソフトウェアアーキテクチャの ADR の決まり5): ファイルを読むことだけを置き、判断は置かない。
  判断のモジュール (`Template`) と混ぜない (#103)。

  公開の API (同じ ADR の決まり3): 工場の機能 (`BrainCase.Factory`) の外にある、
  工場の Mix のタスク (`mix brain_case.factory.*`) から呼ぶ。
  """

  alias BrainCase.Factory.IssueCheck.Template

  # テンプレートの選び方の設定で、テンプレートではないファイル
  @not_templates ["config.yml", "config.yaml"]

  @doc "ディレクトリの中のテンプレート (config.yml を除く *.yml と *.yaml) を、すべて読む"
  @spec load(Path.t()) :: {:ok, [Template.t()]} | {:error, String.t()}
  def load(dir) do
    with {:ok, files} <- list_templates(dir) do
      files
      |> Enum.map(&load_file(dir, &1))
      |> collect()
    end
  end

  defp list_templates(dir) do
    case File.ls(dir) do
      {:ok, entries} ->
        entries
        |> Enum.filter(&(Path.extname(&1) in [".yml", ".yaml"] and &1 not in @not_templates))
        |> Enum.sort()
        |> non_empty(dir)

      {:error, reason} ->
        {:error, "#{dir}: テンプレートのディレクトリを読めない (#{:file.format_error(reason)})"}
    end
  end

  defp non_empty([], dir), do: {:error, "#{dir}: テンプレートが1つもない"}
  defp non_empty(files, _dir), do: {:ok, files}

  defp load_file(dir, file) do
    case YamlElixir.read_from_file(Path.join(dir, file)) do
      {:ok, yaml} -> Template.from_map(yaml, file)
      {:error, error} -> {:error, "#{file}: YAML として読めない (#{Exception.message(error)})"}
    end
  end

  defp collect(results) do
    case Enum.find(results, &match?({:error, _}, &1)) do
      nil -> {:ok, Enum.map(results, fn {:ok, template} -> template end)}
      error -> error
    end
  end
end
