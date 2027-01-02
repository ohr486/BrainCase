defmodule BrainCase.Factory.Activity.CountTest do
  @moduledoc false
  # 利用状況の記録から、期間を決めて数えるテスト (templates/brain/README.md の「利用状況」の「数え方」の表)
  use ExUnit.Case, async: true
  use ExUnitProperties

  alias BrainCase.Factory.Activity.Count
  alias BrainCase.Factory.Record
  alias BrainCase.Factory.Record.Row
  alias BrainCase.Factory.Record.Row.ActivityEvent
  alias BrainCase.Factory.Test.Generators

  @from ~U[2027-01-01 00:00:00Z]
  @to ~U[2027-02-01 00:00:00Z]

  defp event(event, fields \\ []) do
    defaults = %{
      event_id: "#{event}:#{System.unique_integer([:positive])}",
      event: event,
      kind: "issue",
      number: 1,
      actor_role: "human",
      work_issue: 1,
      worker: "factory",
      label: nil,
      review_state: nil,
      occurred_at: ~U[2027-01-10 00:00:00Z]
    }

    struct!(ActivityEvent, Map.merge(defaults, Map.new(fields)))
  end

  test "記録がなければ、どれも 0 で、分けた一覧は空になる" do
    assert Count.count([], @from, @to) == %{
             "issues_opened" => %{"total" => 0, "by" => []},
             "pull_requests" => %{
               "opened" => 0,
               "merged" => 0,
               "opened_by" => [],
               "merged_by" => []
             },
             "reviews" => %{
               "submitted" => 0,
               "factory" => 0,
               "submitted_by" => [],
               "factory_by" => []
             },
             "factory_interventions" => %{"total" => 0, "by" => []}
           }
  end

  test "起票は、役目と作業者ごとに数え、null も1つの分け方として出す" do
    rows = [
      event("issue_opened", worker: "local-agent"),
      event("issue_opened", worker: "local-agent"),
      event("issue_opened", worker: nil),
      event("issue_opened", actor_role: "workflow", worker: nil)
    ]

    assert Count.count(rows, @from, @to)["issues_opened"] == %{
             "total" => 4,
             "by" => [
               %{"actor_role" => "human", "worker" => nil, "count" => 1},
               %{"actor_role" => "human", "worker" => "local-agent", "count" => 2},
               %{"actor_role" => "workflow", "worker" => nil, "count" => 1}
             ]
           }
  end

  test "期間は、始まりを含み、終わりを含まない" do
    rows = [
      event("issue_opened", occurred_at: ~U[2026-12-31 23:59:59Z]),
      event("issue_opened", occurred_at: @from),
      event("issue_opened", occurred_at: ~U[2027-01-31 23:59:59Z]),
      event("issue_opened", occurred_at: @to)
    ]

    assert Count.count(rows, @from, @to)["issues_opened"]["total"] == 2
  end

  test "実装は、作った PR とマージした PR を、作業者ごとに数える" do
    rows = [
      event("pr_opened", kind: "pull_request", worker: "factory"),
      event("pr_opened", kind: "pull_request", worker: "human"),
      event("pr_merged", kind: "pull_request", worker: "factory"),
      event("pr_closed", kind: "pull_request", worker: "human")
    ]

    assert Count.count(rows, @from, @to)["pull_requests"] == %{
             "opened" => 2,
             "merged" => 1,
             "opened_by" => [
               %{"worker" => "factory", "count" => 1},
               %{"worker" => "human", "count" => 1}
             ],
             "merged_by" => [%{"worker" => "factory", "count" => 1}]
           }
  end

  test "レビューは、役目とレビューの種類ごとに数え、工場の AI のレビューは別に数える。行へのコメントは数えない" do
    rows = [
      event("review_submitted", kind: "pull_request", review_state: "approved"),
      event("review_submitted", kind: "pull_request", review_state: "commented"),
      event("review_comment_created", kind: "pull_request"),
      event("factory_review_created", kind: "pull_request", actor_role: "factory")
    ]

    assert Count.count(rows, @from, @to)["reviews"] == %{
             "submitted" => 2,
             "factory" => 1,
             "submitted_by" => [
               %{"actor_role" => "human", "review_state" => "approved", "count" => 1},
               %{"actor_role" => "human", "review_state" => "commented", "count" => 1}
             ],
             "factory_by" => [%{"actor_role" => "factory", "count" => 1}]
           }
  end

  describe "工場の作業への人の手入れ" do
    test "工場の作業で人が動かした出来事を数え、人がすることに決まっている操作は数えない" do
      rows = [
        # 数える: 工場の PR へのコメント (修正の頼みなど)、変えてほしいというレビュー、ほかのラベル、閉じた
        event("comment_created", kind: "pull_request"),
        event("review_submitted", kind: "pull_request", review_state: "changes_requested"),
        event("label_added", label: "factory:stopped"),
        event("issue_closed"),
        # 数えない: 起票、種類と作業者のラベル、承認、マージ、行へのコメント
        event("issue_opened"),
        event("label_added", label: "type:task"),
        event("label_added", label: "worker:factory"),
        event("review_submitted", kind: "pull_request", review_state: "approved"),
        event("pr_merged", kind: "pull_request"),
        event("review_comment_created", kind: "pull_request"),
        # 数えない: 工場の作業でないもの、人でないもの
        event("comment_created", worker: "local-agent"),
        event("comment_created", worker: nil),
        event("comment_created", actor_role: "factory"),
        event("comment_created", actor_role: "workflow")
      ]

      assert Count.count(rows, @from, @to)["factory_interventions"] == %{
               "total" => 4,
               "by" => [
                 %{"event" => "comment_created", "count" => 1},
                 %{"event" => "issue_closed", "count" => 1},
                 %{"event" => "label_added", "count" => 1},
                 %{"event" => "review_submitted", "count" => 1}
               ]
             }
    end

    test "工場が実装を始めてよい印は、Issue ごとの最初の1回を数えず、2回目からを数える" do
      rows = [
        event("label_added",
          number: 1,
          label: "factory:ready",
          occurred_at: ~U[2027-01-10 00:00:00Z]
        ),
        event("label_added",
          number: 1,
          label: "factory:ready",
          occurred_at: ~U[2027-01-12 00:00:00Z]
        ),
        event("label_added", number: 2, label: "factory:ready", work_issue: 2)
      ]

      assert Count.count(rows, @from, @to)["factory_interventions"]["total"] == 1
    end

    test "PR に付けた印は、最初の1回でも数える" do
      rows = [event("label_added", kind: "pull_request", number: 5, label: "factory:ready")]

      assert Count.count(rows, @from, @to)["factory_interventions"]["total"] == 1
    end

    test "最初の1回は Issue に付けた印だけから決め、前に同じ番号の PR に付けた印があっても変えない" do
      rows = [
        # 期間の前に、同じ番号の PR に付けた印がある
        event("label_added",
          kind: "pull_request",
          number: 5,
          label: "factory:ready",
          occurred_at: ~U[2026-12-20 00:00:00Z]
        ),
        event("label_added",
          kind: "issue",
          number: 5,
          label: "factory:ready",
          occurred_at: ~U[2027-01-12 00:00:00Z]
        )
      ]

      assert Count.count(rows, @from, @to)["factory_interventions"]["total"] == 0
    end

    test "人が付けると決まっていないラベル (needs:* など) は、付けても数える" do
      rows = [
        event("label_added", label: "needs:template"),
        event("label_added", label: "other")
      ]

      assert Count.count(rows, @from, @to)["factory_interventions"] == %{
               "total" => 2,
               "by" => [%{"event" => "label_added", "count" => 2}]
             }
    end

    test "印を外したことと、取り込む前に外れた承認 (dismissed) は数える" do
      rows = [
        event("label_removed", label: "factory:ready"),
        event("review_submitted", kind: "pull_request", review_state: "dismissed")
      ]

      assert Count.count(rows, @from, @to)["factory_interventions"]["by"] == [
               %{"event" => "label_removed", "count" => 1},
               %{"event" => "review_submitted", "count" => 1}
             ]
    end

    test "最初の1回は、期間の外の記録も含めて決める" do
      rows = [
        # 期間の前に、最初の1回がある
        event("label_added", label: "factory:ready", occurred_at: ~U[2026-12-20 00:00:00Z]),
        event("label_added", label: "factory:ready", occurred_at: ~U[2027-01-10 00:00:00Z])
      ]

      assert Count.count(rows, @from, @to)["factory_interventions"] == %{
               "total" => 1,
               "by" => [%{"event" => "label_added", "count" => 1}]
             }
    end

    test "最初の1回は、渡した行の並びによらず、時刻の順で決める" do
      first = event("label_added", label: "factory:ready", occurred_at: ~U[2027-01-10 00:00:00Z])
      second = event("label_added", label: "factory:ready", occurred_at: ~U[2027-01-12 00:00:00Z])

      assert Count.count([second, first], @from, ~U[2027-01-11 00:00:00Z])[
               "factory_interventions"
             ]["total"] ==
               0
    end
  end

  describe "性質 (プロパティベーステスト)" do
    # 行は、工場の印と同じ Issue と同じ時刻が重なりやすいものにする (Issue ごとの最初の印の決め方を確かめるため)
    property "数えた結果は、行の並びによらない" do
      check all records <-
                  uniq_list_of(Generators.crowded_activity_record(),
                    uniq_fun: & &1["event_id"],
                    max_length: 40
                  ),
                keys <- list_of(integer(), length: length(records)),
                max_run_time: Generators.max_run_time() do
        content = Enum.map_join(records, "\n", &Record.encode(:activity_events, &1))
        {rows, []} = Row.parse(:activity_events, "f", content)

        reordered =
          rows
          |> Enum.zip(keys)
          |> Enum.sort_by(fn {_row, key} -> key end)
          |> Enum.map(fn {row, _key} -> row end)

        assert Count.count(reordered, @from, @to) == Count.count(rows, @from, @to)
      end
    end
  end
end
