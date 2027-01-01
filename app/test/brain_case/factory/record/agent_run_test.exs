defmodule BrainCase.Factory.Record.AgentRunTest do
  use ExUnit.Case, async: true

  alias BrainCase.Factory.Record.AgentRun
  alias BrainCase.Factory.Record.GitHub.Artifact
  alias BrainCase.Factory.Record.GitHub.Job
  alias BrainCase.Factory.Record.GitHub.PullRequest
  alias BrainCase.Factory.Record.GitHub.Step
  alias BrainCase.Factory.Record.GitHub.WorkflowRun
  alias BrainCase.Factory.Record.Workflow.AgentReport
  alias BrainCase.Factory.Record.Workflow.JobInfo

  @run %WorkflowRun{id: 100, attempt: 1, started_at: ~U[2026-12-31 23:59:00Z]}
  @started ~U[2027-01-01 00:00:00Z]
  @finished ~U[2027-01-01 00:20:00Z]
  # ジョブが始まった時刻と、ジョブの情報の artifact ができた時刻 (ジョブの始まりとエージェントの step の始まりの間)
  @job_started ~U[2026-12-31 23:59:30Z]
  @uploaded ~U[2026-12-31 23:59:50Z]

  defp info(job_type, overrides \\ []) do
    struct!(
      %JobInfo{
        job_type: job_type,
        issue_number: 12,
        pr_number: nil,
        agent_step: "Run the agent",
        agent_timeout_minutes: 45
      },
      overrides
    )
  end

  defp job(name, overrides \\ []) do
    step = %Step{
      name: Keyword.get(overrides, :step_name, "Run the agent"),
      conclusion: Keyword.get(overrides, :step_conclusion, "success"),
      started_at: Keyword.get(overrides, :started_at, @started),
      completed_at: Keyword.get(overrides, :completed_at, @finished)
    }

    %Job{
      name: name,
      conclusion: Keyword.get(overrides, :conclusion, "success"),
      started_at: Keyword.get(overrides, :job_started_at, @job_started),
      completed_at: Keyword.get(overrides, :job_completed_at, ~U[2027-01-01 00:25:00Z]),
      steps: [
        %Step{
          name: "Set up job",
          conclusion: "success",
          started_at: @started,
          completed_at: @started
        },
        step
      ]
    }
  end

  defp report(job_type, subtype \\ "success"),
    do: %AgentReport{
      job_type: job_type,
      subtype: subtype,
      turns: 17,
      cost_usd: 0.57,
      model: "claude-opus-5-5"
    }

  defp pull(number, overrides \\ []) do
    struct!(
      %PullRequest{
        number: number,
        author: "braincase-factory[bot]",
        head_ref: "claude/issue-12-20270101-0000",
        merged: false,
        created_at: ~U[2027-01-01 00:15:00Z],
        closed_at: nil
      },
      overrides
    )
  end

  # ジョブの情報の artifact (工場のワークフローが、エージェントを動かす前に上げたもの)
  defp uploaded(job_type, overrides \\ []) do
    attempt = Keyword.get(overrides, :attempt, 1)

    %Artifact{
      name: "factory-record-#{attempt}-#{job_type}-job-info",
      created_at: Keyword.get(overrides, :created_at, @uploaded)
    }
  end

  defp build_one(info, job, reports \\ [], pulls \\ []) do
    AgentRun.build(@run, [job], [info], reports, pulls, [uploaded(info.job_type)])
  end

  test "実装で PR ができたら success にし、ジョブの情報、申告の値、GitHub の時刻から行を作る" do
    result = build_one(info("implement"), job("implement"), [report("implement")], [pull(34)])

    assert result.skipped == []

    assert result.records == [
             %{
               "schema" => 1,
               "issue_number" => 12,
               "pr_number" => 34,
               "run_id" => 100,
               "run_attempt" => 1,
               "job_type" => "implement",
               "result" => "success",
               "turns" => 17,
               "cost_usd" => 0.57,
               "model" => "claude-opus-5-5",
               "started_at" => "2027-01-01T00:00:00Z",
               "finished_at" => "2027-01-01T00:20:00Z"
             }
           ]
  end

  test "実装の PR は、工場の App が作り、Issue のブランチで、実行の間にできたものだけを当てる" do
    pulls = [
      pull(1, author: "someone"),
      pull(2, head_ref: "claude/issue-120-x"),
      pull(3, created_at: ~U[2026-12-31 23:59:59Z]),
      pull(4, created_at: ~U[2027-01-01 00:25:01Z])
    ]

    [record] = build_one(info("implement"), job("implement"), [], pulls).records
    assert record["pr_number"] == nil
    assert record["result"] == "no_pr"

    [record] =
      build_one(info("implement"), job("implement"), [], [pull(8), pull(7, created_at: @started)]).records

    assert record["pr_number"] == 7
  end

  test "Issue の番号が分からない実装は、PR を探さない" do
    [record] =
      build_one(info("implement", issue_number: nil), job("implement"), [], [pull(34)]).records

    assert record["pr_number"] == nil
    assert record["issue_number"] == nil
  end

  test "申告の値がなければ、ターン数、見積もりの額、モデルを null にする" do
    [record] = build_one(info("implement"), job("implement"), [], [pull(34)]).records
    assert {record["turns"], record["cost_usd"], record["model"]} == {nil, nil, nil}
    assert record["result"] == "success"
  end

  test "申告で上限に当たったと分かれば、max_turns か max_budget にする (ほかの結果より先に見る)" do
    failed = job("implement", conclusion: "failure", step_conclusion: "failure")

    [record] =
      build_one(info("implement"), failed, [report("implement", "error_max_turns")]).records

    assert record["result"] == "max_turns"

    [record] =
      build_one(info("implement"), failed, [report("implement", "error_max_budget_usd")]).records

    assert record["result"] == "max_budget"
  end

  test "エージェントの step が時間の上限まで動いたら、timeout にする" do
    timed_out =
      job("implement",
        conclusion: "failure",
        step_conclusion: "failure",
        completed_at: ~U[2027-01-01 00:45:00Z]
      )

    [record] = build_one(info("implement"), timed_out).records
    assert record["result"] == "timeout"
  end

  test "ジョブか step が取り消されたら、cancelled にする" do
    [record] = build_one(info("fix", pr_number: 34), job("fix", conclusion: "cancelled")).records
    assert record["result"] == "cancelled"

    [record] =
      build_one(info("fix", pr_number: 34), job("fix", step_conclusion: "cancelled")).records

    assert record["result"] == "cancelled"
  end

  test "修正とレビューは、ジョブが成功したら success、失敗したら error にする" do
    review = info("review", pr_number: 34, agent_step: "Review the pull request")
    review_job = job("review / review", step_name: "Review the pull request")

    [record] = build_one(review, review_job, [report("review")]).records

    assert {record["job_type"], record["result"], record["pr_number"]} ==
             {"review", "success", 34}

    [record] = build_one(info("fix", pr_number: 34), job("fix", conclusion: "failure")).records
    assert record["result"] == "error"
  end

  test "実装のエージェントの step が失敗したら、error にする" do
    failed = job("implement", conclusion: "failure", step_conclusion: "failure")

    [record] =
      build_one(info("implement"), failed, [report("implement", "error_during_execution")]).records

    assert record["result"] == "error"
  end

  test "step の終わった時刻がなければ、ジョブの終わった時刻を使う" do
    [record] = build_one(info("fix", pr_number: 34), job("fix", completed_at: nil)).records
    assert record["finished_at"] == "2027-01-01T00:25:00Z"
  end

  test "エージェントが動かなかったジョブは、行を作らず理由を返す" do
    cases = [
      {[], "ジョブがない"},
      {[job("implement", step_name: "Other")], "step (Run the agent) がない"},
      {[job("implement", step_conclusion: "skipped")], "動いていない"},
      {[job("implement", step_conclusion: nil)], "動いていない"},
      {[job("implement", started_at: nil)], "始まった時刻がない"},
      {[job("implement", completed_at: nil, job_completed_at: nil)], "終わった時刻がない"},
      {[job("implement", started_at: ~U[2026-12-31 23:58:59Z])], "前の試行から引き継いだジョブ"}
    ]

    for {jobs, reason} <- cases do
      result = AgentRun.build(@run, jobs, [info("implement")], [], [], [uploaded("implement")])
      assert result.records == []
      assert [%{"job_type" => "implement", "reason" => message}] = result.skipped
      assert message =~ reason
    end
  end

  test "失敗したジョブだけを動かし直した試行では、動かし直したジョブだけを記録する" do
    # レビューだけを動かし直した2回目の試行。実装のジョブは、前の試行の時刻のまま一覧に入る
    rerun = %WorkflowRun{id: 100, attempt: 2, started_at: ~U[2027-01-01 01:00:00Z]}
    review = info("review", pr_number: 34, agent_step: "Review the pull request")

    jobs = [
      job("implement"),
      job("review / review",
        step_name: "Review the pull request",
        job_started_at: ~U[2027-01-01 01:00:30Z],
        started_at: ~U[2027-01-01 01:01:00Z],
        completed_at: ~U[2027-01-01 01:05:00Z]
      )
    ]

    # 実装のジョブの情報の artifact は、前の試行の名前 (試行の番号が 1) のもの
    artifacts = [
      uploaded("implement"),
      uploaded("review", attempt: 2, created_at: ~U[2027-01-01 01:00:50Z])
    ]

    result = AgentRun.build(rerun, jobs, [info("implement"), review], [], [pull(34)], artifacts)

    assert [%{"job_type" => "review", "run_attempt" => 2, "started_at" => "2027-01-01T01:01:00Z"}] =
             result.records

    assert result.skipped == [%{"job_type" => "implement", "reason" => "前の試行から引き継いだジョブ"}]
  end

  test "ジョブの情報があるジョブだけを記録する (実装とレビューの2つ)" do
    review = info("review", pr_number: 34, agent_step: "Review the pull request")

    jobs = [
      job("not for the factory", conclusion: "skipped"),
      job("implement"),
      job("review / review", step_name: "Review the pull request")
    ]

    artifacts = [uploaded("implement"), uploaded("review")]

    result =
      AgentRun.build(
        @run,
        jobs,
        [info("implement"), review],
        [report("review")],
        [pull(34)],
        artifacts
      )

    assert Enum.map(result.records, &{&1["job_type"], &1["pr_number"], &1["turns"]}) ==
             [{"implement", 34, nil}, {"review", 34, 17}]
  end

  test "ジョブの情報の artifact が、ジョブが始まってからエージェントの step が始まるまでにできていなければ、行を作らない" do
    # エージェントが後から上げ直したもの (消して作り直すと、できた時刻が新しくなる) や、前のジョブのエージェントが
    # 前もって作ったものを、偽物として使わない
    cases = [
      {[], "ジョブの情報の artifact がない"},
      {[uploaded("implement", attempt: 2)], "ジョブの情報の artifact がない"},
      {[uploaded("review")], "ジョブの情報の artifact がない"},
      {[uploaded("implement", created_at: ~U[2027-01-01 00:00:01Z])], "の間にできていない"},
      {[uploaded("implement", created_at: ~U[2026-12-31 23:59:29Z])], "の間にできていない"},
      {[uploaded("implement"), uploaded("implement")], "同じ名前のジョブの情報の artifact が2つ以上ある"}
    ]

    for {artifacts, reason} <- cases do
      result = AgentRun.build(@run, [job("implement")], [info("implement")], [], [], artifacts)
      assert result.records == []
      assert [%{"job_type" => "implement", "reason" => message}] = result.skipped
      assert message =~ reason
    end

    job = job("implement", job_started_at: nil)
    result = AgentRun.build(@run, [job], [info("implement")], [], [], [uploaded("implement")])
    assert [%{"reason" => "ジョブの始まった時刻がない"}] = result.skipped
  end

  test "ジョブの情報の artifact が、ジョブの始まりやエージェントの step の始まりと同じ時刻にできたものは使う" do
    for created_at <- [@job_started, @started] do
      artifacts = [uploaded("implement", created_at: created_at)]
      result = AgentRun.build(@run, [job("implement")], [info("implement")], [], [], artifacts)
      assert [%{"job_type" => "implement"}] = result.records
    end
  end
end
