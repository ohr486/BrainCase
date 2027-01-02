defmodule BrainCase.Factory.Record.RowTest do
  @moduledoc false
  # 記録のファイル (JSON Lines) の行を、境界で構造体にするテスト
  use ExUnit.Case, async: true
  use ExUnitProperties

  alias BrainCase.Factory.Record
  alias BrainCase.Factory.Record.Row
  alias BrainCase.Factory.Test.Generators

  @agent_run %{
    "schema" => 1,
    "issue_number" => 156,
    "pr_number" => 157,
    "run_id" => 53_112_027_648,
    "run_attempt" => 1,
    "job_type" => "implement",
    "result" => "success",
    "turns" => 16,
    "cost_usd" => 0.78,
    "model" => "claude-opus-5-5",
    "started_at" => "2027-01-01T08:18:05Z",
    "finished_at" => "2027-01-01T08:19:34Z"
  }

  @pull_request %{
    "schema" => 1,
    "issue_number" => 156,
    "pr_number" => 157,
    "merged" => true,
    "fix_requests" => 0,
    "human_pushes" => 0,
    "ready_at" => "2027-01-01T08:17:33Z",
    "opened_at" => "2027-01-01T08:19:18Z",
    "checks_passed_at" => "2027-01-01T08:19:33Z",
    "closed_at" => "2027-01-01T08:23:34Z"
  }

  defp lines(rows), do: Enum.map_join(rows, "\n", &JSON.encode!/1) <> "\n"

  describe "エージェントの実行の記録" do
    test "行を構造体にする" do
      assert {[run], []} =
               Row.parse(:agent_runs, "factory/agent_runs/2027-01.jsonl", lines([@agent_run]))

      assert %Row.AgentRun{
               issue_number: 156,
               pr_number: 157,
               job_type: "implement",
               result: "success",
               cost_usd: 0.78,
               finished_at: ~U[2027-01-01 08:19:34Z]
             } = run
    end

    test "PR の番号と見積もりの額は null でもよい" do
      row = Map.merge(@agent_run, %{"pr_number" => nil, "result" => "no_pr", "cost_usd" => nil})

      assert {[%Row.AgentRun{pr_number: nil, cost_usd: nil}], []} =
               Row.parse(:agent_runs, "a.jsonl", lines([row]))
    end

    test "空の行は飛ばす" do
      assert {[_run], []} =
               Row.parse(:agent_runs, "a.jsonl", "\n" <> JSON.encode!(@agent_run) <> "\n\n")
    end
  end

  describe "PR の記録" do
    test "行を構造体にする" do
      assert {[pr], []} = Row.parse(:pull_requests, "p.jsonl", lines([@pull_request]))

      assert %Row.PullRequest{
               pr_number: 157,
               merged: true,
               fix_requests: 0,
               human_pushes: 0,
               ready_at: ~U[2027-01-01 08:17:33Z],
               opened_at: ~U[2027-01-01 08:19:18Z],
               checks_passed_at: ~U[2027-01-01 08:19:33Z],
               closed_at: ~U[2027-01-01 08:23:34Z]
             } = pr
    end

    test "工場が実装を始めてよい印を付けた時刻と、必須のチェックが通った時刻は null でもよい" do
      row = Map.merge(@pull_request, %{"ready_at" => nil, "checks_passed_at" => nil})

      assert {[%Row.PullRequest{ready_at: nil, checks_passed_at: nil}], []} =
               Row.parse(:pull_requests, "p.jsonl", lines([row]))
    end
  end

  describe "数えない行" do
    test "壊れた行は、ファイルと行の番号と理由を添えて返し、ほかの行は読む" do
      content = JSON.encode!(@agent_run) <> "\n{壊れている\n" <> JSON.encode!(@agent_run) <> "\n"

      assert {[_first, _second], [ignored]} = Row.parse(:agent_runs, "a.jsonl", content)
      assert %{"file" => "a.jsonl", "line" => 2, "reason" => reason} = ignored
      assert reason =~ "JSON"
    end

    test "記録の形の版が知らない値の行は数えない" do
      row = Map.put(@agent_run, "schema", 2)

      assert {[], [%{"line" => 1, "reason" => reason}]} =
               Row.parse(:agent_runs, "a.jsonl", lines([row]))

      assert reason =~ "記録の形の版"
    end

    test "項目の値の形が違う行は数えない" do
      for {field, value} <- [
            {"issue_number", "156"},
            {"result", nil},
            {"cost_usd", -1},
            {"finished_at", "昨日"}
          ] do
        row = Map.put(@agent_run, field, value)

        assert {[], [%{"reason" => reason}]} = Row.parse(:agent_runs, "a.jsonl", lines([row])),
               "#{field} が #{inspect(value)} の行を数えた"

        assert reason =~ field
      end
    end

    test "実行の種類と結果が、記録の形の表にない値の行は数えない" do
      for {field, value} <- [{"job_type", "Implement"}, {"result", "succeeded"}] do
        row = Map.put(@agent_run, field, value)

        assert {[], [%{"reason" => reason}]} = Row.parse(:agent_runs, "a.jsonl", lines([row])),
               "#{field} が #{inspect(value)} の行を数えた"

        assert reason =~ field
        assert reason =~ value
      end
    end

    test "記録の形の表にある実行の種類と結果は、どれも読む" do
      rows =
        for job_type <- ~w(implement fix review),
            result <- ~w(success no_pr max_turns max_budget timeout error cancelled),
            do: Map.merge(@agent_run, %{"job_type" => job_type, "result" => result})

      assert {read, []} = Row.parse(:agent_runs, "a.jsonl", lines(rows))
      assert length(read) == 21
    end

    test "PR の記録の項目の値の形が違う行は数えない" do
      for {field, value} <- [
            {"merged", "true"},
            {"fix_requests", -1},
            {"human_pushes", nil},
            {"closed_at", nil}
          ] do
        row = Map.put(@pull_request, field, value)

        assert {[], [%{"reason" => reason}]} =
                 Row.parse(:pull_requests, "p.jsonl", lines([row])),
               "#{field} が #{inspect(value)} の行を数えた"

        assert reason =~ field
      end
    end

    test "JSON のオブジェクトでない行は数えない" do
      assert {[], [%{"line" => 1}]} = Row.parse(:pull_requests, "p.jsonl", "[1, 2]\n")
    end
  end

  describe "利用状況" do
    @activity_event %{
      "schema" => 1,
      "event_id" => "review_submitted:1",
      "event" => "review_submitted",
      "kind" => "pull_request",
      "number" => 157,
      "actor_role" => "human",
      "work_issue" => 156,
      "worker" => "factory",
      "label" => nil,
      "review_state" => "approved",
      "occurred_at" => "2027-01-01T08:23:00Z"
    }

    test "行を構造体にする" do
      assert {[event], []} = Row.parse(:activity_events, "a.jsonl", lines([@activity_event]))

      assert event == %Row.ActivityEvent{
               event_id: "review_submitted:1",
               event: "review_submitted",
               kind: "pull_request",
               number: 157,
               actor_role: "human",
               work_issue: 156,
               worker: "factory",
               label: nil,
               review_state: "approved",
               occurred_at: ~U[2027-01-01 08:23:00Z]
             }
    end

    test "役目、作業の Issue、作業者、ラベル、レビューの種類は null でもよい" do
      row =
        Map.merge(@activity_event, %{
          "event" => "comment_created",
          "actor_role" => nil,
          "work_issue" => nil,
          "worker" => nil,
          "review_state" => nil
        })

      assert {[event], []} = Row.parse(:activity_events, "a.jsonl", lines([row]))

      assert %Row.ActivityEvent{actor_role: nil, work_issue: nil, worker: nil, review_state: nil} =
               event
    end

    test "記録の形の表にない値の行は、数えずに理由を返す" do
      bad = [
        {"event", "issue_transferred"},
        {"kind", "discussion"},
        {"actor_role", "someone"},
        {"worker", "robot"},
        {"review_state", "pending"},
        {"label", "bug"},
        {"number", 0},
        {"occurred_at", "2027-01-01"}
      ]

      for {key, value} <- bad do
        assert {[], [%{"file" => "a.jsonl", "line" => 1, "reason" => reason}]} =
                 Row.parse(
                   :activity_events,
                   "a.jsonl",
                   lines([Map.put(@activity_event, key, value)])
                 )

        assert reason =~ key
      end
    end

    test "ラベルは、工場と Issue の仕組みのラベルの名前か other を読む" do
      for label <- ~w(type:task needs:template factory:ready worker:factory other) do
        row = Map.merge(@activity_event, %{"event" => "label_added", "label" => label})

        assert {[%Row.ActivityEvent{label: ^label}], []} =
                 Row.parse(:activity_events, "a.jsonl", lines([row]))
      end
    end

    test "ラベルの出来事にラベルがない行と、レビューに種類がない行は、数えずに理由を返す" do
      bad = [
        {%{"event" => "label_added", "label" => nil}, "label"},
        {%{"event" => "label_removed", "label" => nil}, "label"},
        {%{"event" => "review_submitted", "review_state" => nil}, "review_state"}
      ]

      for {fields, key} <- bad do
        assert {[], [%{"reason" => reason}]} =
                 Row.parse(
                   :activity_events,
                   "a.jsonl",
                   lines([Map.merge(@activity_event, fields)])
                 )

        assert reason =~ key
      end
    end
  end

  describe "性質 (プロパティベーステスト)" do
    property "利用状況の行は、書いてから読むと元に戻る" do
      check all record <- Generators.activity_record(), max_run_time: Generators.max_run_time() do
        line = Record.encode(:activity_events, record)

        assert {[row], []} = Row.parse(:activity_events, "f", line)

        assert %{
                 "event_id" => row.event_id,
                 "event" => row.event,
                 "kind" => row.kind,
                 "number" => row.number,
                 "actor_role" => row.actor_role,
                 "work_issue" => row.work_issue,
                 "worker" => row.worker,
                 "label" => row.label,
                 "review_state" => row.review_state,
                 "occurred_at" => DateTime.to_iso8601(row.occurred_at)
               } == Map.delete(record, "schema")
      end
    end

    property "どんな行も、落ちずに、読めた行か数えなかった行のどちらかになる (黙って捨てない)" do
      line =
        one_of([
          string(:printable),
          Generators.broken_activity_line(),
          map(Generators.activity_record(), &Record.encode(:activity_events, &1))
        ])

      check all lines <- list_of(line), max_run_time: Generators.max_run_time() do
        content = Enum.join(lines, "\n")
        nonblank = content |> String.split("\n") |> Enum.reject(&(String.trim(&1) == ""))

        {rows, ignored} = Row.parse(:activity_events, "f", content)

        assert length(rows) + length(ignored) == length(nonblank)
      end
    end
  end
end
