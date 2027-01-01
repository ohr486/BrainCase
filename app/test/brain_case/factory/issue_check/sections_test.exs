defmodule BrainCase.Factory.IssueCheck.SectionsTest do
  use ExUnit.Case, async: true

  alias BrainCase.Factory.IssueCheck.Sections

  describe "split/2" do
    test "見出しごとに、本文の順の行に分ける" do
      body = "### 目的\n\n1行目\n2行目\n\n### 作業者\n\n人 (worker:human)"

      assert Sections.split(body, ["目的", "作業者"]) == %{
               "目的" => ["", "1行目", "2行目", ""],
               "作業者" => ["", "人 (worker:human)"]
             }
    end

    test "本文にない見出しは、結果に入らない" do
      assert Sections.split("### 目的\n\nx", ["目的", "作業者"]) == %{"目的" => ["", "x"]}
    end

    test "最初の見出しより前の行と、テンプレートにない見出しの行は、欄の中身にする (前の行は捨てる)" do
      body = "前置き\n### 目的\n### 小見出し\nx"

      assert Sections.split(body, ["目的"]) == %{"目的" => ["### 小見出し", "x"]}
    end

    test "同じ見出しが2つあれば、最初のものを使い、後ろのものの中身は捨てる" do
      body = "### 目的\n前\n### 目的\n後ろ"

      assert Sections.split(body, ["目的"]) == %{"目的" => ["前"]}
    end

    test "改行が CRLF でも分ける" do
      assert Sections.split("### 目的\r\nx", ["目的"]) == %{"目的" => ["x"]}
    end
  end
end
