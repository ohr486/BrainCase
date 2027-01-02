defmodule BrainCase.Factory.CodeFenceTest do
  use ExUnit.Case, async: true

  alias BrainCase.Factory.CodeFence

  # 行をたどり、コードブロックの外の行だけを返す
  defp text(body) do
    body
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

  test "開いたときと同じ印で、数が同じか多い行で閉じる" do
    assert text("```\na\n````\nb") == ["b"]
    assert text("````\n```\na\n````\nb") == ["b"]
    assert text("~~~\n```\na\n~~~\nb") == ["b"]
  end

  test "字下げなしで開いたものは、4つ以上の字下げの行では閉じない。字下げして開いたものは、字下げを見ずに閉じる" do
    assert text("```\n    ```\na\n```\nb") == ["b"]
    assert text("- A\n  ```\n  x\n    ```\n- B") == ["- A", "- B"]
  end

  test "閉じる行の後ろに文があれば閉じない" do
    assert text("```\n```elixir\na\n```\nb") == ["b"]
  end

  test "``` の後ろに ` があれば、開く行にしない" do
    assert text("```a`b\nc") == ["```a`b", "c"]
    assert text("~~~a`b\nc\n~~~\nd") == ["d"]
  end

  test "引用の中のコードブロックを見分け、引用が終わると閉じる" do
    assert text("> ```\n> - [x] A\n> ```\nb") == ["b"]
    assert text("> ```\n> a\nb") == ["b"]
  end

  test "indented?/1 は、開く行の字下げが4つ以上かを返す" do
    {:code, fence} = CodeFence.next(nil, "    ```")
    assert CodeFence.indented?(fence)
    {:code, fence} = CodeFence.next(nil, "   ```")
    refute CodeFence.indented?(fence)
  end

  test "strip_quotes/2 と indent_width/1" do
    assert CodeFence.strip_quotes("> > a", :all) == {2, "a"}
    assert CodeFence.strip_quotes("> > a", 1) == {1, "> a"}
    assert CodeFence.indent_width("\t  a") == 6
  end
end
