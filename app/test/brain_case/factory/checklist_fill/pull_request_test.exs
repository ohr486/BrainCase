defmodule BrainCase.Factory.ChecklistFill.PullRequestTest do
  use ExUnit.Case, async: true

  alias BrainCase.Factory.ChecklistFill.PullRequest

  defp event(pull_request),
    do: JSON.encode!(%{"action" => "closed", "pull_request" => pull_request})

  test "PR のイベントから、番号、本文、マージされたかを取り出す" do
    json = event(%{"number" => 70, "merged" => true, "body" => "- [x] 条件"})

    assert PullRequest.parse(json) ==
             {:ok, %PullRequest{number: 70, merged: true, body: "- [x] 条件"}}
  end

  test "merged が true でなければ、マージされていないとする。本文が null なら nil にする" do
    assert {:ok, %PullRequest{merged: false, body: nil}} =
             PullRequest.parse(event(%{"number" => 70, "merged" => false, "body" => nil}))

    assert {:ok, %PullRequest{merged: false}} =
             PullRequest.parse(event(%{"number" => 70, "body" => ""}))
  end

  test "PR のイベントが読めなければ、エラーにする" do
    assert {:error, message} = PullRequest.parse("{")
    assert message =~ "JSON"
    assert {:error, message} = PullRequest.parse("[]")
    assert message =~ "オブジェクト"
    assert {:error, message} = PullRequest.parse(JSON.encode!(%{}))
    assert message =~ "pull_request"
  end

  test "PR の番号か本文の形が違えば、エラーにする" do
    assert {:error, message} =
             PullRequest.parse(event(%{"number" => "70", "merged" => true, "body" => ""}))

    assert message =~ "number"

    assert {:error, message} =
             PullRequest.parse(event(%{"number" => 70, "merged" => true, "body" => 1}))

    assert message =~ "body"
  end
end
