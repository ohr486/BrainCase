defmodule BrainCase.Factory.MarkdownText.InlineTest do
  use ExUnit.Case, async: true

  alias BrainCase.Factory.MarkdownText.Inline

  describe "scan/2" do
    test "同じ行で閉じるコメントを外す" do
      assert Inline.scan("a <!-- b --> c <!-- d --> e", nil) == {:visible, "a  c  e", nil}
    end

    test "インラインのコードの中の `<!--` は外さない。コメントの中の ` は数えない" do
      assert Inline.scan("``a <!-- b`` c", nil) == {:visible, "``a <!-- b`` c", nil}
      assert Inline.scan("a <!-- ` --> b", nil) == {:visible, "a  b", nil}
    end

    test "閉じないコメントは、前までの文と残りを返す" do
      assert Inline.scan("a <!-- b --> c <!-- d", nil) == {:open, "a  c ", "<!-- d"}
    end

    test "閉じていないインラインのコードを、次の行に渡す" do
      assert Inline.scan("a `b", nil) == {:visible, "a `b", 1}
      assert Inline.scan("c` d", 1) == {:visible, "c` d", nil}
    end

    test "続いているかもしれないインラインのコードと `<!--` が同じ行にあれば、決めない" do
      assert Inline.scan("c <!-- d -->", 1) == {:uncertain, 1}
      assert Inline.scan("a `b <!-- c -->", nil) == {:uncertain, 1}
    end
  end

  test "ticks/2 は、` の並びを同じ数どうしで組にする" do
    assert Inline.ticks("a `` b ` c `` d `", nil) == 1
    assert Inline.ticks("a ` b", 2) == 2
    assert Inline.ticks("a `` b", 2) == nil
  end
end
