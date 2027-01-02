defmodule BrainCase.Factory.MarkdownTextTest do
  use ExUnit.Case, async: true

  alias BrainCase.Factory.MarkdownText

  doctest MarkdownText

  # 画面での見え方は、GitHub の Markdown の API (gh api /markdown、mode=gfm) で確かめた (#205)

  defp visible(lines), do: Enum.map(lines, &{:visible, &1})
  defp uncertain(lines), do: Enum.map(lines, &{:uncertain, &1})

  describe "読む簡単な形" do
    test "コードブロック (``` と ~~~) の中の行と、印の行を外す" do
      body = "a\n```\nb\n```\nc\n~~~ text\nd\n```\ne\n~~~\nf"
      assert MarkdownText.lines(body) == visible(["a", "c", "f"])
    end

    test "4つ以上の字下げの印の行では、コードブロックを閉じない" do
      assert MarkdownText.lines("```\n    ```\n- [x] A\n```\n- [x] B") == visible(["- [x] B"])
    end

    test "空の行のない4つ以上の字下げの行は、リストの続きとして見える" do
      assert MarkdownText.lines("- a\n    - [x] b") == visible(["- a", "    - [x] b"])
    end

    test "字下げなしの `<!--` から `-->` で終わる行までと、閉じていなければ本文の終わりまでを外す" do
      assert MarkdownText.lines("a\n<!--\nb\n-->\nc") == visible(["a", "c"])
      assert MarkdownText.lines("a\n<!-- b\nc") == visible(["a"])
      assert MarkdownText.lines("<!-->\nb\n-->") == visible(["b", "-->"])
    end

    test "1行のコメントは、引用やリストの中でも外す" do
      assert MarkdownText.lines("- [x] A\n  <!-- x -->\n- [x] B") ==
               visible(["- [x] A", "- [x] B"])

      assert MarkdownText.lines("> <!-- x -->\nb") == visible(["b"])
    end

    test "行の途中の、同じ行で閉じるコメントを外す。`<!-->` は、そこで閉じる" do
      assert MarkdownText.lines("a <!-- b --> c") == visible(["a  c"])
      assert MarkdownText.lines("# h <!-- b --> c") == visible(["# h  c"])
      assert MarkdownText.lines("a <!--> c") == visible(["a  c"])
    end

    test "空の行で段落が終われば、前の段落の ` は効かない" do
      assert MarkdownText.lines("a `b`\n\nc <!-- d --> e") == visible(["a `b`", "", "c  e"])
    end

    test "行の終わりの CR は残す" do
      assert MarkdownText.lines("a\r\nb <!-- c -->\r\n") == visible(["a\r", "b \r", ""])
    end

    test "空の本文は、空の行1つにする" do
      assert MarkdownText.lines("") == visible([""])
    end
  end

  describe "それ以外の形は、その行から本文の終わりまでを見えるか分からない行にする" do
    test "#205 の再現の手順 (行をまたぐ行の途中のコメント)" do
      body = "Issue: #1\n- [x] A → 根拠 <!--\n  - 要確認: テストを1つ消した\n-->\n- [x] B"

      assert MarkdownText.lines(body) ==
               visible(["Issue: #1"]) ++
                 uncertain(["- [x] A → 根拠 <!--", "  - 要確認: テストを1つ消した", "-->", "- [x] B"])
    end

    test "インラインのコードや、無効にした印や、HTML のそばのコメント" do
      assert MarkdownText.lines("a `<!--` b\n```\n-->\n- [x] X\n```") ==
               uncertain(["a `<!--` b", "```", "-->", "- [x] X", "```"])

      assert MarkdownText.lines("x \\` <!-- y ` z\n2. [x] A\n-->") ==
               uncertain(["x \\` <!-- y ` z", "2. [x] A", "-->"])

      assert MarkdownText.lines("a `b`\nc <!-- d --> e") ==
               visible(["a `b`"]) ++ uncertain(["c <!-- d --> e"])
    end

    test "見出しや表の行の、閉じていない `<!--`" do
      body = "Issue: #1\n# 見出し <!--\nIssue: #2\n-->"

      assert MarkdownText.lines(body) ==
               visible(["Issue: #1"]) ++ uncertain(["# 見出し <!--", "Issue: #2", "-->"])
    end

    test "`<!--` が2つある行と、`-->` の後ろに文がある行 (画面では、チェックボックスにならない文)" do
      assert MarkdownText.lines("<!-- a --> b <!-- c\n\n- [x] A") ==
               uncertain(["<!-- a --> b <!-- c", "", "- [x] A"])

      assert MarkdownText.lines("<!-- a --> - [x] item\nz") ==
               uncertain(["<!-- a --> - [x] item", "z"])

      assert MarkdownText.lines("<!--\nx\n--> <!-- y\n\n- [x] A") ==
               uncertain(["--> <!-- y", "", "- [x] A"])

      assert MarkdownText.lines("a <!--> c <!---> d") == uncertain(["a <!--> c <!---> d"])
    end

    test "引用やリストの中の、行をまたぐコメント" do
      body = "- [x] A\n  <!--\n要確認: x\n-->\n- [x] B"

      assert MarkdownText.lines(body) ==
               visible(["- [x] A"]) ++ uncertain(["  <!--", "要確認: x", "-->", "- [x] B"])

      assert MarkdownText.lines("> <!--\n> x\n> -->\nb") ==
               uncertain(["> <!--", "> x", "> -->", "b"])
    end

    test "リストの印と同じ行のコードブロックの印と、4つ以上の字下げで開くコードブロック" do
      assert MarkdownText.lines("- [ ] 前\n- ```\n  - [x] A\n  ```") ==
               visible(["- [ ] 前"]) ++ uncertain(["- ```", "  - [x] A", "  ```"])

      assert MarkdownText.lines("- a\n    ```\n    b") ==
               visible(["- a"]) ++ uncertain(["    ```", "    b"])
    end

    test "字下げして開いたコードブロックの中の、字下げを外すと閉じる印になる行 (画面では、リストの中で閉じる)" do
      body = "- [x] 条件A\n  ```\n  x\n    ```\n  - 要確認: テスト"

      assert MarkdownText.lines(body) ==
               visible(["- [x] 条件A"]) ++ uncertain(["    ```", "  - 要確認: テスト"])

      assert MarkdownText.lines("1. [x] A\n   ```\n   x\n\n     ```\n   - 要確認: x") ==
               visible(["1. [x] A"]) ++ uncertain(["     ```", "   - 要確認: x"])
    end

    test "リストの中で開いたコードブロックを、開いたときと同じか、3つまでの字下げの印で閉じれば、後ろは見える" do
      assert MarkdownText.lines("- [x] A\n  ```\n  x\n  ```\n- [x] B") ==
               visible(["- [x] A", "- [x] B"])

      assert MarkdownText.lines("- [x] A\n  ```\n  x\n   ```\n- 要確認: y") ==
               visible(["- [x] A", "- 要確認: y"])
    end

    test "すぐ前が段落の文ではない4つ以上の字下げの行 (画面では、字下げのコードブロック)" do
      for before <- [
            "## 見出し",
            "本文\n--",
            "本文\n  --",
            "本文\r\n--\r",
            "***\r",
            "```\nx\n```",
            "<!-- c -->",
            "***",
            "| a |\n| - |"
          ] do
        body = before <> "\n    - [x] 条件A"

        assert {:uncertain, "    - [x] 条件A"} in MarkdownText.lines(body), body
        refute {:visible, "    - [x] 条件A"} in MarkdownText.lines(body), body
      end

      assert MarkdownText.lines("本文\n>     - [x] 条件A") ==
               visible(["本文"]) ++ uncertain([">     - [x] 条件A"])
    end

    test "CRLF の本文の、中身のないリストの項目の後の、深い字下げの行 (画面では、項目の中のコードブロック)" do
      for body <- [
            "a\r\n\r\n*\r\n      - [x] 条件A\r",
            "+\r\n      - [x] 条件A\r",
            "1.\r\n       - [x] 条件A\r",
            "1)\r\n       - [x] 条件A\r"
          ] do
        refute Enum.any?(MarkdownText.lines(body), &match?({:visible, "    " <> _}, &1)), body
      end
    end

    test "字下げのある引用の印と、リストの印の後の引用の印 (リストと引用が重なる所)" do
      assert MarkdownText.lines("- > ```\n  > - [x] A\n  > ```\n- [x] B") ==
               uncertain(["- > ```", "  > - [x] A", "  > ```", "- [x] B"])

      assert MarkdownText.lines("- a\n  - b\n    > ```\n    > - [x] A\n    > ```") ==
               visible(["- a", "  - b"]) ++ uncertain(["    > ```", "    > - [x] A", "    > ```"])

      assert MarkdownText.lines("- 前\n  > ```\n  > x\n> ```\n> - [x] A\n> ```") ==
               visible(["- 前"]) ++ uncertain(["  > ```", "  > x", "> ```", "> - [x] A", "> ```"])

      assert MarkdownText.lines("> > a\n> b") == visible(["> > a", "> b"])
    end

    test "字下げして開いたコードブロックの中の、浅い字下げの行" do
      body = "- [x] A\n  ```\ncode\n  ```\n- [x] B"

      assert MarkdownText.lines(body) ==
               visible(["- [x] A"]) ++ uncertain(["code", "  ```", "- [x] B"])
    end

    test "空の行の後の4つ以上の字下げ (字下げのコードブロックか、リストの続き)" do
      body = "text\n\n    - [x] A\n\n- [x] B"

      assert MarkdownText.lines(body) ==
               visible(["text", ""]) ++ uncertain(["    - [x] A", "", "- [x] B"])
    end

    test "HTML の塊" do
      assert MarkdownText.lines("a\n<details>\n- [x] A") ==
               visible(["a"]) ++ uncertain(["<details>", "- [x] A"])
    end
  end
end
