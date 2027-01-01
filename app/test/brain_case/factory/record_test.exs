defmodule BrainCase.Factory.RecordTest do
  use ExUnit.Case, async: true

  alias BrainCase.Factory.Record

  defp run_record(overrides \\ %{}) do
    Map.merge(
      %{
        "schema" => 1,
        "issue_number" => 12,
        "pr_number" => 34,
        "run_id" => 100,
        "run_attempt" => 1,
        "job_type" => "implement",
        "result" => "success",
        "turns" => 17,
        "cost_usd" => 0.5,
        "model" => "claude-opus-5-5",
        "started_at" => "2027-01-31T23:50:00Z",
        "finished_at" => "2027-02-01T00:10:00Z"
      },
      overrides
    )
  end

  defp pr_record(overrides \\ %{}) do
    Map.merge(
      %{
        "schema" => 1,
        "issue_number" => 12,
        "pr_number" => 34,
        "merged" => true,
        "fix_requests" => 0,
        "human_pushes" => 0,
        "ready_at" => "2027-01-01T00:00:00Z",
        "opened_at" => "2027-01-01T00:20:00Z",
        "checks_passed_at" => "2027-01-01T00:30:00Z",
        "closed_at" => "2027-01-02T00:00:00Z"
      },
      overrides
    )
  end

  test "項目を正本の表の順に並べた1行の JSON にする" do
    line = Record.encode(:agent_runs, run_record())

    assert String.starts_with?(
             line,
             ~s({"schema":1,"issue_number":12,"pr_number":34,"run_id":100,)
           )

    assert String.ends_with?(line, ~s("finished_at":"2027-02-01T00:10:00Z"}))
    assert JSON.decode!(line) == run_record()

    assert String.starts_with?(
             Record.encode(:pull_requests, pr_record()),
             ~s({"schema":1,"issue_number":12,"pr_number":34,"merged":true)
           )
  end

  test "記録を、記録の時刻の UTC の月のファイルに分ける (エージェントの実行は finished_at、PR は closed_at)" do
    january = run_record(%{"run_id" => 1, "finished_at" => "2027-01-31T23:59:59Z"})
    february = run_record(%{"run_id" => 2})

    assert Record.group(:agent_runs, [february, january]) ==
             {:ok,
              [
                {"factory/agent_runs/2027-01.jsonl", [january]},
                {"factory/agent_runs/2027-02.jsonl", [february]}
              ]}

    assert Record.group(:pull_requests, [pr_record()]) ==
             {:ok, [{"factory/pull_requests/2027-01.jsonl", [pr_record()]}]}
  end

  test "形の違う記録は、エラーにする" do
    assert {:error, message} =
             Record.group(:agent_runs, [run_record(), Map.delete(run_record(), "model")])

    assert message =~ "1 番目"
    assert {:error, _message} = Record.group(:agent_runs, [run_record(%{"schema" => 2})])

    assert {:error, _message} =
             Record.group(:agent_runs, [run_record(%{"finished_at" => "2027-02-01"})])

    assert {:error, _message} = Record.group(:pull_requests, [run_record()])
    assert {:error, _message} = Record.group(:agent_runs, ["not a record"])
    assert {:error, _message} = Record.new_lines(:agent_runs, [pr_record()], "")
  end

  test "ファイルにまだない行だけを返す。同じ鍵の行は、ファイルにあっても、新しい記録の中で重なっても1回だけ" do
    existing = Record.encode(:agent_runs, run_record()) <> "\n\n"
    review = run_record(%{"job_type" => "review"})
    retried = run_record(%{"run_attempt" => 2})

    assert Record.new_lines(:agent_runs, [run_record(), review, review, retried], existing) ==
             {:ok, [Record.encode(:agent_runs, review), Record.encode(:agent_runs, retried)]}

    assert Record.new_lines(:agent_runs, [run_record()], existing) == {:ok, []}
  end

  test "PR の記録は、PR の番号と閉じた時刻の組で見分ける (開き直して、また閉じたときは別の行)" do
    existing = Record.encode(:pull_requests, pr_record())
    reclosed = pr_record(%{"closed_at" => "2027-01-03T00:00:00Z"})

    assert Record.new_lines(:pull_requests, [pr_record(), reclosed], existing) ==
             {:ok, [Record.encode(:pull_requests, reclosed)]}
  end

  test "今のファイルの行が読めなければ、エラーにする" do
    assert {:error, message} =
             Record.new_lines(:agent_runs, [run_record()], "{\"schema\":1}\nnot json\n")

    assert message =~ "2 行目"
    assert {:error, _message} = Record.new_lines(:agent_runs, [run_record()], "[1]")
  end

  defp activity_record(overrides \\ %{}) do
    Map.merge(
      %{
        "schema" => 1,
        "event_id" => "comment_created:1",
        "event" => "comment_created",
        "kind" => "issue",
        "number" => 12,
        "actor_role" => "human",
        "work_issue" => 12,
        "worker" => "local-agent",
        "label" => nil,
        "review_state" => nil,
        "occurred_at" => "2027-01-31T23:59:59Z"
      },
      overrides
    )
  end

  test "利用状況は、occurred_at の UTC の月の activity/events のファイルに分け、event_id が同じ行は書かない" do
    january = activity_record()

    february =
      activity_record(%{
        "event_id" => "comment_created:2",
        "occurred_at" => "2027-02-01T00:00:00Z"
      })

    assert Record.group(:activity_events, [february, january]) ==
             {:ok,
              [
                {"activity/events/2027-01.jsonl", [january]},
                {"activity/events/2027-02.jsonl", [february]}
              ]}

    existing = Record.encode(:activity_events, january) <> "\n"

    # 同じ event_id は、ほかの項目 (取り込むときに読む worker など) が違っても書かない
    again = activity_record(%{"worker" => "human"})

    assert Record.new_lines(:activity_events, [again, february, february], existing) ==
             {:ok, [Record.encode(:activity_events, february)]}

    assert String.starts_with?(
             Record.encode(:activity_events, january),
             ~s({"schema":1,"event_id":"comment_created:1","event":"comment_created",)
           )
  end

  test "記録の種類の名前を読む" do
    assert Record.parse_kind("agent_runs") == {:ok, :agent_runs}
    assert Record.parse_kind("pull_requests") == {:ok, :pull_requests}
    assert Record.parse_kind("activity_events") == {:ok, :activity_events}
    assert {:error, message} = Record.parse_kind("other")
    assert message =~ "agent_runs、pull_requests、activity_events のどれでもない"
  end

  test "工場の App のログイン名と、記録の形の版" do
    assert Record.factory_login() == "braincase-factory[bot]"
    assert Record.schema() == 1
    assert "finished_at" in Record.fields(:agent_runs)
    assert "closed_at" in Record.fields(:pull_requests)
  end
end
