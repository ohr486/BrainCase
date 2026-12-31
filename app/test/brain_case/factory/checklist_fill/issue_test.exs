defmodule BrainCase.Factory.ChecklistFill.IssueTest do
  use ExUnit.Case, async: true

  alias BrainCase.Factory.ChecklistFill.Issue

  test "Issue (REST API の形) から本文を取り出す。null なら nil にする" do
    assert Issue.parse(JSON.encode!(%{"number" => 54, "body" => "- [ ] 条件"})) ==
             {:ok, %Issue{body: "- [ ] 条件"}}

    assert Issue.parse(JSON.encode!(%{"number" => 54, "body" => nil})) == {:ok, %Issue{body: nil}}
  end

  test "Issue が読めないか、本文の形が違えば、エラーにする" do
    assert {:error, message} = Issue.parse("{")
    assert message =~ "JSON"
    assert {:error, message} = Issue.parse("[]")
    assert message =~ "オブジェクト"
    assert {:error, message} = Issue.parse(JSON.encode!(%{"body" => 1}))
    assert message =~ "body"
    assert {:error, message} = Issue.parse(JSON.encode!(%{}))
    assert message =~ "body"
  end
end
