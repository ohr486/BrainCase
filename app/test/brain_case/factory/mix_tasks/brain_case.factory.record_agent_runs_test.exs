defmodule Mix.Tasks.BrainCase.Factory.RecordAgentRunsTest do
  use ExUnit.Case, async: false

  alias Mix.Tasks.BrainCase.Factory.RecordAgentRuns

  @moduletag :tmp_dir

  setup do
    # Mix.shell().info の出力を、テストの出力に混ぜない
    Mix.shell(Mix.Shell.Process)
    on_exit(fn -> Mix.shell(Mix.Shell.IO) end)
  end

  @run %{"id" => 100, "run_attempt" => 1, "run_started_at" => "2026-12-31T23:59:00Z"}
  @jobs %{
    "jobs" => [
      %{
        "name" => "implement",
        "conclusion" => "success",
        "started_at" => "2026-12-31T23:59:30Z",
        "completed_at" => "2027-01-01T00:25:00Z",
        "steps" => [
          %{
            "name" => "Run the agent",
            "conclusion" => "success",
            "started_at" => "2027-01-01T00:00:00Z",
            "completed_at" => "2027-01-01T00:20:00Z"
          }
        ]
      },
      %{
        "name" => "review / review",
        "conclusion" => "skipped",
        "completed_at" => nil,
        "steps" => []
      }
    ]
  }
  @pulls [
    %{
      "number" => 34,
      "user" => %{"login" => "braincase-factory[bot]"},
      "head" => %{"ref" => "claude/issue-12-x"},
      "created_at" => "2027-01-01T00:15:00Z"
    }
  ]
  # ジョブの情報の artifact (REST API の artifact の一覧。全部のページを1つにまとめたもの)
  @artifacts %{
    "artifacts" => [
      %{"name" => "factory-record-1-implement-job-info", "created_at" => "2026-12-31T23:59:50Z"},
      %{
        "name" => "factory-record-1-implement-agent-report",
        "created_at" => "2027-01-01T00:20:10Z"
      }
    ]
  }
  @implement_info %{
    "job_type" => "implement",
    "issue_number" => 12,
    "pr_number" => nil,
    "agent_step" => "Run the agent",
    "agent_timeout_minutes" => 45
  }
  @review_info %{
    @implement_info
    | "job_type" => "review",
      "agent_step" => "Review the pull request"
  }
  @report %{
    "subtype" => "success",
    "num_turns" => 17,
    "total_cost_usd" => 0.57,
    "model" => "claude-opus-5-5"
  }

  defp write_json!(path, value) do
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, JSON.encode!(value))
    path
  end

  defp args(dir, overrides \\ []) do
    inputs = [
      run: write_json!(Path.join(dir, "run.json"), @run),
      jobs: write_json!(Path.join(dir, "jobs.json"), @jobs),
      pulls: write_json!(Path.join(dir, "pulls.json"), @pulls),
      artifacts: write_json!(Path.join(dir, "artifacts.json"), @artifacts),
      workflow_dir: Path.join(dir, "workflow"),
      output: Path.join(dir, "records.json")
    ]

    inputs
    |> Keyword.merge(overrides)
    |> Enum.flat_map(fn {key, value} ->
      ["--" <> String.replace(Atom.to_string(key), "_", "-"), value]
    end)
  end

  defp write_workflow!(dir) do
    write_json!(Path.join(dir, "workflow/implement.job_info.json"), @implement_info)
    write_json!(Path.join(dir, "workflow/review.job_info.json"), @review_info)
    write_json!(Path.join(dir, "workflow/implement.agent_report.json"), @report)
  end

  test "ジョブの情報があるジョブごとに記録の行を作り、動かなかったジョブは理由を書く", %{tmp_dir: dir} do
    write_workflow!(dir)

    RecordAgentRuns.run(args(dir))

    result = dir |> Path.join("records.json") |> File.read!() |> JSON.decode!()
    assert result["status"] == "ok"

    assert [%{"job_type" => "implement", "result" => "success", "pr_number" => 34, "turns" => 17}] =
             result["records"]

    assert [%{"job_type" => "review", "reason" => reason}] = result["skipped"]
    assert reason =~ "Review the pull request"
    assert result["ignored"] == []
    assert_received {:mix_shell, :info, ["record agent runs: ok"]}
  end

  test "エージェントの申告の値の形が違えば、申告はなかったことにして、ほかの記録を残す", %{tmp_dir: dir} do
    write_workflow!(dir)

    write_json!(Path.join(dir, "workflow/implement.agent_report.json"), %{
      @report
      | "num_turns" => -1
    })

    RecordAgentRuns.run(args(dir))

    result = dir |> Path.join("records.json") |> File.read!() |> JSON.decode!()

    assert [%{"job_type" => "implement", "result" => "success", "turns" => nil, "model" => nil}] =
             result["records"]

    assert [%{"file" => "implement.agent_report.json", "reason" => reason}] = result["ignored"]
    assert reason =~ "agent_report.num_turns"
  end

  test "申告の実行の種類は、ファイルの名前から読み、中身の job_type は見ない", %{tmp_dir: dir} do
    write_workflow!(dir)

    # 実装のエージェントが、中身をレビューの申告に書き換えても、実装の申告として読む
    write_json!(
      Path.join(dir, "workflow/implement.agent_report.json"),
      Map.put(@report, "job_type", "review")
    )

    RecordAgentRuns.run(args(dir))

    result = dir |> Path.join("records.json") |> File.read!() |> JSON.decode!()
    assert [%{"job_type" => "implement", "turns" => 17}] = result["records"]
  end

  test "ジョブの情報がなければ、記録の行を作らない", %{tmp_dir: dir} do
    File.mkdir_p!(Path.join(dir, "workflow"))

    RecordAgentRuns.run(args(dir))

    result = dir |> Path.join("records.json") |> File.read!() |> JSON.decode!()
    assert result == %{"status" => "ok", "records" => [], "skipped" => [], "ignored" => []}
  end

  test "ジョブの情報のディレクトリがなければ、止める", %{tmp_dir: dir} do
    assert_raise Mix.Error, ~r/ディレクトリがない/, fn -> RecordAgentRuns.run(args(dir)) end
  end

  test "形の違うジョブの情報は、止めずに使わず、ほかのジョブの記録を残す", %{tmp_dir: dir} do
    # 偽の artifact に壊れたジョブの情報を入れられても、同じ実行のほかの記録を消させない
    write_workflow!(dir)
    File.write!(Path.join(dir, "workflow/fix.job_info.json"), "{")

    RecordAgentRuns.run(args(dir))

    result = dir |> Path.join("records.json") |> File.read!() |> JSON.decode!()
    assert [%{"job_type" => "implement", "issue_number" => 12}] = result["records"]
    assert [%{"file" => "fix.job_info.json", "reason" => _reason}] = result["ignored"]
  end

  test "ほかの実行の種類のファイルに入れたジョブの情報は、その実行の種類の記録に使わない", %{tmp_dir: dir} do
    # 修正のジョブの情報のファイルに、Issue の番号を偽った実装のジョブの情報を入れても、実装の記録は本物のまま
    write_workflow!(dir)

    write_json!(Path.join(dir, "workflow/fix.job_info.json"), %{
      @implement_info
      | "issue_number" => 99
    })

    RecordAgentRuns.run(args(dir))

    result = dir |> Path.join("records.json") |> File.read!() |> JSON.decode!()
    assert [%{"job_type" => "implement", "issue_number" => 12}] = result["records"]
    assert [%{"file" => "fix.job_info.json", "reason" => reason}] = result["ignored"]
    assert reason =~ "job_info.job_type"
  end

  test "形の違う GitHub の入力があれば、ファイルの名前を添えて止める", %{tmp_dir: dir} do
    write_workflow!(dir)
    jobs = write_json!(Path.join(dir, "bad-jobs.json"), %{"jobs" => nil})

    assert_raise Mix.Error, ~r/bad-jobs\.json/, fn ->
      RecordAgentRuns.run(args(dir, jobs: jobs))
    end
  end

  test "入力のファイルが読めなければ、止める", %{tmp_dir: dir} do
    File.mkdir_p!(Path.join(dir, "workflow"))
    missing = Path.join(dir, "missing.json")

    assert_raise Mix.Error, ~r/ファイルを読めない/, fn -> RecordAgentRuns.run(args(dir, run: missing)) end
  end

  test "引数が足りなければ、使い方を示して止める" do
    assert_raise Mix.Error, ~r/--artifacts/, fn ->
      RecordAgentRuns.run(["--run", "run.json"])
    end
  end

  test "ジョブの情報の artifact が、エージェントの step が始まった後にできていれば、記録の行を作らない", %{
    tmp_dir: dir
  } do
    write_workflow!(dir)

    artifacts =
      write_json!(Path.join(dir, "late.json"), %{
        "artifacts" => [
          %{
            "name" => "factory-record-1-implement-job-info",
            "created_at" => "2027-01-01T00:05:00Z"
          }
        ]
      })

    RecordAgentRuns.run(args(dir, artifacts: artifacts))

    result = dir |> Path.join("records.json") |> File.read!() |> JSON.decode!()
    assert result["records"] == []

    assert Enum.any?(
             result["skipped"],
             &(&1["job_type"] == "implement" and &1["reason"] =~ "artifact")
           )
  end
end
