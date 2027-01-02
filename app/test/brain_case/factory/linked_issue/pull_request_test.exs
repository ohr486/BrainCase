defmodule BrainCase.Factory.LinkedIssue.PullRequestTest do
  use ExUnit.Case, async: true

  alias BrainCase.Factory.LinkedIssue.PullRequest

  defp event(pull_request),
    do: JSON.encode!(%{"action" => "closed", "pull_request" => pull_request})

  defp pull(fields) do
    Map.merge(
      %{"user" => %{"login" => "someone"}, "head" => %{"ref" => "feat/1-x"}, "body" => "本文"},
      fields
    )
  end

  test "PR のイベントから、作った人、ブランチの名前、本文を取り出す。本文が null なら nil にする" do
    assert PullRequest.parse(event(pull(%{}))) ==
             {:ok, %PullRequest{author: "someone", head_ref: "feat/1-x", body: "本文"}}

    assert {:ok, %PullRequest{body: nil}} = PullRequest.parse(event(pull(%{"body" => nil})))
  end

  test "PR のイベントが読めなければ、エラーにする" do
    assert {:error, message} = PullRequest.parse("{")
    assert message =~ "JSON"
    assert {:error, message} = PullRequest.parse("[]")
    assert message =~ "オブジェクト"
    assert {:error, message} = PullRequest.parse(JSON.encode!(%{"action" => "closed"}))
    assert message =~ "pull_request"
  end

  test "作った人、ブランチの名前、本文の形が違えば、エラーにする" do
    assert {:error, message} = PullRequest.parse(event(pull(%{"user" => nil})))
    assert message =~ "user.login"
    assert {:error, message} = PullRequest.parse(event(pull(%{"head" => %{"ref" => 1}})))
    assert message =~ "head.ref"
    assert {:error, message} = PullRequest.parse(event(pull(%{"body" => 1})))
    assert message =~ "body"
  end
end
