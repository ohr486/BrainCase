defmodule BrainCase.Factory.MarkdownTextTest do
  use ExUnit.Case, async: true

  alias BrainCase.Factory.MarkdownText

  doctest MarkdownText

  # 画面での見え方は、GitHub の Markdown の API (gh api /markdown、mode=gfm) で確かめた (#205)

  defp visible(lines), do: Enum.map(lines, &{:visible, &1})
  defp uncertain(lines), do: Enum.map(lines, &{:uncertain, &1})

  describe "コードブロック" do
    test "コードブロック (``` と ~~~) の中の行と、印の行を外す" do
      body = "a\n```\nb\n```\nc\n~~~ text\nd\n```\ne\n~~~\nf"
      assert MarkdownText.lines(body) == visible(["a", "c", "f"])
    end

    test "閉じる前の行が画面でコードでも、`-->` があってもコメントにしない" do
      body = "a `<!--` b\n```\n-->\n- [x] X\n```\n- [x] Y"
      assert MarkdownText.lines(body) == visible(["a `<!--` b", "- [x] Y"])
    end

    test "空の行の後の4つ以上の字下げの行は、見えるか分からない行にする (字下げのコードブロックか、リストの続き)" do
      body = "text\n\n    - [x] A\n\n- [x] B"

      assert MarkdownText.lines(body) ==
               visible(["text", ""]) ++ uncertain(["    - [x] A"]) ++ visible(["", "- [x] B"])
    end

    test "空の行のない4つ以上の字下げの行は、リストの続きとして見える" do
      assert MarkdownText.lines("- a\n    - [x] b") == visible(["- a", "    - [x] b"])
    end

    test "字下げして開いたコードブロックに、浅い字下げの行があれば、その後をすべて見えるか分からない行にする" do
      body = "- [x] A\n  ```\ncode\n  ```\n- [x] B"

      assert MarkdownText.lines(body) ==
               visible(["- [x] A"]) ++ uncertain(["code", "  ```", "- [x] B"])
    end
  end

  describe "行の頭のコメントの塊" do
    test "`-->` のある行までを外す" do
      assert MarkdownText.lines("a\n<!--\nb\n-->\nc") == visible(["a", "c"])
    end

    test "閉じていなければ、本文の終わりまでを外す" do
      assert MarkdownText.lines("a\n<!-- b\nc") == visible(["a"])
    end

    test "`-->` の後ろに文があれば、その行を見えるか分からない行にする (画面では、チェックボックスにならない文)" do
      body = "<!-- a --> - [x] item\nz"
      assert MarkdownText.lines(body) == uncertain(["<!-- a --> - [x] item"]) ++ visible(["z"])
    end

    test "`<!-->` は、そこで閉じる" do
      assert MarkdownText.lines("<!-->\nb\n-->") == visible(["b", "-->"])
    end

    test "リストや引用の中で、塊が中に収まっていれば外す" do
      assert MarkdownText.lines("- [x] A\n  <!--\n  x\n  -->\n- [x] B") ==
               visible(["- [x] A", "- [x] B"])

      assert MarkdownText.lines("> <!--\n> x\n> -->\nb") == visible(["b"])
    end

    test "リストや引用の中の塊が、閉じる前に外に出たら、その後をすべて見えるか分からない行にする" do
      body = "- [x] A\n  <!--\n要確認: x\n-->\n- [x] B"

      assert MarkdownText.lines(body) ==
               visible(["- [x] A"]) ++ uncertain(["  <!--", "要確認: x", "-->", "- [x] B"])

      assert MarkdownText.lines("> <!--\nx\n-->") == uncertain(["> <!--", "x", "-->"])
    end
  end

  describe "行の途中のコメント" do
    test "同じ行の `-->` までを外す。`<!-->` と `<!--->` は、そこで閉じる" do
      assert MarkdownText.lines("a <!-- b --> c") == visible(["a  c"])
      assert MarkdownText.lines("a <!--> c <!---> d") == visible(["a  c  d"])
    end

    test "インラインのコードの中の `<!--` は、コメントにしない" do
      assert MarkdownText.lines("a `<!--` b\nc") == visible(["a `<!--` b", "c"])
    end

    test "後の行で閉じ、間に段落を終わらせる行がなければ、間の行を外し、閉じる行を見えるか分からない行にする" do
      body = "a <!-- b\nc --> d\ne"

      assert MarkdownText.lines(body) ==
               visible(["a "]) ++ uncertain(["c --> d"]) ++ visible(["e"])
    end

    test "後の行で閉じ、間にリストの項目などがあれば、間の行をすべて見えるか分からない行にする" do
      body = "- [x] A <!--\n  - 要確認: x\n-->\nb"

      assert MarkdownText.lines(body) ==
               uncertain(["- [x] A <!--", "  - 要確認: x", "-->"]) ++ visible(["b"])
    end

    test "空の行かコードブロックまでに閉じなければ、コメントにしない" do
      assert MarkdownText.lines("a <!-- b\n\nc -->") == visible(["a <!-- b", "", "c -->"])
      assert MarkdownText.lines("a <!--\n```\n-->\n```\nb") == visible(["a <!--", "b"])
    end

    test "前の行から続くかもしれないインラインのコードと同じ行の `<!--` は、見えるか分からない行にする" do
      assert MarkdownText.lines("a `b\nc <!-- d --> e`") ==
               visible(["a `b"]) ++ uncertain(["c <!-- d --> e`"])

      assert MarkdownText.lines("a `b\n\nc <!-- d --> e") == visible(["a `b", "", "c  e"])
    end
  end

  describe "ほかの HTML" do
    test "HTML の塊 (<details> など) は、空の行まで見えるか分からない行にする" do
      body = "<details>\n- [x] A\n\n- [x] B"

      assert MarkdownText.lines(body) ==
               uncertain(["<details>", "- [x] A"]) ++ visible(["", "- [x] B"])
    end

    test "<pre> などは、閉じるタグの行まで見えるか分からない行にする" do
      body = "<pre>\na\n\nb\n</pre>\nc"

      assert MarkdownText.lines(body) ==
               uncertain(["<pre>", "a", "", "b", "</pre>"]) ++ visible(["c"])

      assert MarkdownText.lines("<pre>a</pre>\nb") ==
               uncertain(["<pre>a</pre>"]) ++ visible(["b"])
    end

    test "HTML の塊の中の閉じていない `<!--` は、その後をすべて見えるか分からない行にする" do
      assert MarkdownText.lines("<details>\n<!--\n\n- [x] B") ==
               uncertain(["<details>", "<!--", "", "- [x] B"])

      assert MarkdownText.lines("<div><!--\n\nb") == uncertain(["<div><!--", "", "b"])
    end
  end

  test "行の終わりの CR は残す" do
    assert MarkdownText.lines("a\r\nb <!-- c -->\r\n") == visible(["a\r", "b \r", ""])

    assert MarkdownText.lines("a <!-- b\r\nc --> d\r\n") ==
             visible(["a \r"]) ++ uncertain(["c --> d\r"]) ++ visible([""])
  end

  test "空の本文は、空の行1つにする" do
    assert MarkdownText.lines("") == visible([""])
  end
end
