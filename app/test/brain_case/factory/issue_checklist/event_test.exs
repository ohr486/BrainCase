defmodule BrainCase.Factory.IssueChecklist.EventTest do
  use ExUnit.Case, async: true

  alias BrainCase.Factory.IssueChecklist.Event

  defp event_json(action, issue), do: JSON.encode!(%{"action" => action, "issue" => issue})

  test "issues のイベントから、イベントの種類、閉じた理由、本文を取り出す" do
    json =
      event_json("closed", %{"number" => 39, "body" => "- [ ] a", "state_reason" => "completed"})

    assert Event.parse(json) ==
             {:ok, %Event{action: "closed", state_reason: "completed", body: "- [ ] a"}}
  end

  test "閉じた理由がないか null なら nil、本文が null なら nil にする" do
    assert {:ok, %Event{state_reason: nil, body: nil}} =
             Event.parse(event_json("edited", %{"body" => nil}))

    assert {:ok, %Event{state_reason: nil}} =
             Event.parse(event_json("edited", %{"body" => "", "state_reason" => nil}))
  end

  test "JSON として読めなければ、エラーにする" do
    assert {:error, message} = Event.parse("{")
    assert message =~ "JSON"
  end

  test "JSON のオブジェクトでなければ、エラーにする" do
    assert {:error, message} = Event.parse("[]")
    assert message =~ "オブジェクト"
  end

  test "action が文字列でなければ、エラーにする" do
    assert {:error, message} = Event.parse(JSON.encode!(%{"issue" => %{"body" => ""}}))
    assert message =~ "action"
  end

  test "issue がないイベントは、エラーにする" do
    assert {:error, message} = Event.parse(JSON.encode!(%{"action" => "closed"}))
    assert message =~ "issue"
  end

  test "閉じた理由が文字列でも null でもなければ、エラーにする" do
    assert {:error, message} =
             Event.parse(event_json("closed", %{"body" => "", "state_reason" => 1}))

    assert message =~ "state_reason"
  end

  test "本文が文字列でも null でもなければ、エラーにする" do
    json = event_json("closed", %{"body" => 1, "state_reason" => "completed"})

    assert {:error, message} = Event.parse(json)
    assert message =~ "body"
  end
end
