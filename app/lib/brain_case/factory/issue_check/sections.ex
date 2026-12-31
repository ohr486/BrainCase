defmodule BrainCase.Factory.IssueCheck.Sections do
  @moduledoc """
  Issue の本文を、テンプレートの見出し (`### <見出し>`) で欄に分ける。

  必須の欄がそろっているかの確かめ (`BrainCase.Factory.IssueCheck`) と、担い手のラベルの読み取り
  (`BrainCase.Factory.IssueCheck.Worker`) が、同じ分け方を使うため、ここの1か所に置く。

  工場の機能 (`BrainCase.Factory`) の中からだけ呼ぶ (公開の API ではない)。
  """

  @doc """
  本文を、見出しごとの行のリスト (本文の順) に分ける。本文にない見出しは、結果に入らない。

  - テンプレートにない ### の行は、欄の中身として扱う
  - 同じ見出しが2つあれば、最初のものを使い、後ろのものの中身は捨てる
  - コードブロック (```) の中の行も区別せずに見る。テンプレートの見出しは決まった日本語なので、
    たまたま一致することはまずない
  """
  @spec split(String.t(), [String.t()]) :: %{String.t() => [String.t()]}
  def split(body, headings) do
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

    Map.new(sections, fn {name, lines} -> {name, Enum.reverse(lines)} end)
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
end
