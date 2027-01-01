defmodule BrainCase.Factory.IssueCheck.EventTest do
  use ExUnit.Case, async: true

  alias BrainCase.Factory.IssueCheck.Event
  alias BrainCase.Factory.IssueCheck.Issue

  defp event_json(issue), do: JSON.encode!(%{"action" => "opened", "issue" => issue})

  test "GitHub の issues のイベントから、本文、ラベル、作った日時を取り出す" do
    json =
      event_json(%{
        "number" => 30,
        "body" => "### 目的\n\nx",
        "labels" => [%{"name" => "type:task", "color" => "ededed"}, %{"name" => "factory:ready"}],
        "created_at" => "2026-12-29T01:02:03Z"
      })

    assert {:ok, %Issue{} = issue} = Event.parse(json)
    assert issue.body == "### 目的\n\nx"
    assert issue.labels == ["type:task", "factory:ready"]
    assert issue.created_at == ~U[2026-12-29 01:02:03Z]
  end

  test "本文が null の Issue も読める" do
    json = event_json(%{"body" => nil, "labels" => [], "created_at" => "2026-12-29T01:02:03Z"})

    assert {:ok, %Issue{body: nil, labels: []}} = Event.parse(json)
  end

  test "JSON として読めなければ、エラーにする" do
    assert {:error, message} = Event.parse("{")
    assert message =~ "JSON"
  end

  test "issue がないイベントは、エラーにする" do
    assert {:error, message} = Event.parse(JSON.encode!(%{"action" => "opened"}))
    assert message =~ "issue"
  end

  test "作った日時が読めなければ、エラーにする" do
    json = event_json(%{"body" => "", "labels" => [], "created_at" => "昨日"})

    assert {:error, message} = Event.parse(json)
    assert message =~ "created_at"
  end

  test "ラベルの形が違えば、エラーにする" do
    json =
      event_json(%{
        "body" => "",
        "labels" => ["type:task"],
        "created_at" => "2026-12-29T01:02:03Z"
      })

    assert {:error, message} = Event.parse(json)
    assert message =~ "labels"
  end

  test "本文、ラベル、作った日時の型が違うか、ないときは、エラーにする" do
    valid = %{"body" => "", "labels" => [], "created_at" => "2026-12-29T01:02:03Z"}

    for {field, value} <- [{"body", 1}, {"labels", "type:task"}, {"created_at", nil}] do
      assert {:error, message} = Event.parse(event_json(Map.put(valid, field, value)))
      assert message =~ field
    end

    assert {:error, message} = Event.parse(event_json(Map.delete(valid, "created_at")))
    assert message =~ "created_at"
  end
end
