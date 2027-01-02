defmodule BrainCase.Factory.MarkdownTextTest do
  use ExUnit.Case, async: true

  alias BrainCase.Factory.MarkdownText

  doctest MarkdownText

  test "コードブロック (``` と ~~~) の中の行と、印の行を外す" do
    body = "a\n```\nb\n```\nc\n~~~ text\nd\n```\ne\n~~~\nf"
    assert MarkdownText.text_lines(body) == ["a", "c", "f"]
  end

  test "HTML のコメントを外す。行をまたぐコメントと、閉じていないコメントも外す" do
    assert MarkdownText.text_lines("a\n<!--\nb\n-->\nc") == ["a", "", "c"]
    assert MarkdownText.text_lines("a <!-- b --> c") == ["a  c"]
    assert MarkdownText.text_lines("a\n<!-- b\nc") == ["a", ""]
  end

  test "行の終わりの CR は残す" do
    assert MarkdownText.text_lines("a\r\nb\r\n") == ["a\r", "b\r", ""]
  end

  test "空の本文は、空の行1つにする" do
    assert MarkdownText.text_lines("") == [""]
  end
end
