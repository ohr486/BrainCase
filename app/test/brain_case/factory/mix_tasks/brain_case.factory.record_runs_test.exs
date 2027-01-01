defmodule Mix.Tasks.BrainCase.Factory.RecordRunsTest do
  use ExUnit.Case, async: false

  alias Mix.Tasks.BrainCase.Factory.RecordRuns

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
  @implement_meta %{
    "job_type" => "implement",
    "issue_number" => 12,
    "pr_number" => nil,
    "agent_step" => "Run the agent",
    "agent_timeout_minutes" => 45
  }
  @review_meta %{
    @implement_meta
    | "job_type" => "review",
      "agent_step" => "Review the pull request"
  }
  @agent %{
    "job_type" => "implement",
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
      meta_dir: Path.join(dir, "meta"),
      output: Path.join(dir, "records.json")
    ]

    inputs
    |> Keyword.merge(overrides)
    |> Enum.flat_map(fn {key, value} ->
      ["--" <> String.replace(Atom.to_string(key), "_", "-"), value]
    end)
  end

  defp write_meta!(dir) do
    write_json!(Path.join(dir, "meta/implement.meta.json"), @implement_meta)
    write_json!(Path.join(dir, "meta/review.meta.json"), @review_meta)
    write_json!(Path.join(dir, "meta/implement.agent.json"), @agent)
  end

  test "ジョブの情報があるジョブごとに記録の行を作り、動かなかったジョブは理由を書く", %{tmp_dir: dir} do
    write_meta!(dir)

    RecordRuns.run(args(dir))

    result = dir |> Path.join("records.json") |> File.read!() |> JSON.decode!()
    assert result["status"] == "ok"

    assert [%{"job_type" => "implement", "result" => "success", "pr_number" => 34, "turns" => 17}] =
             result["records"]

    assert [%{"job_type" => "review", "reason" => reason}] = result["skipped"]
    assert reason =~ "Review the pull request"
    assert result["ignored"] == []
    assert_received {:mix_shell, :info, ["record runs: ok"]}
  end

  test "エージェントの申告の値の形が違えば、申告はなかったことにして、ほかの記録を残す", %{tmp_dir: dir} do
    write_meta!(dir)
    write_json!(Path.join(dir, "meta/implement.agent.json"), %{@agent | "num_turns" => -1})

    RecordRuns.run(args(dir))

    result = dir |> Path.join("records.json") |> File.read!() |> JSON.decode!()

    assert [%{"job_type" => "implement", "result" => "success", "turns" => nil, "model" => nil}] =
             result["records"]

    assert [%{"file" => "implement.agent.json", "reason" => reason}] = result["ignored"]
    assert reason =~ "agent.num_turns"
  end

  test "申告の実行の種類は、ファイルの名前から読み、中身の job_type は見ない", %{tmp_dir: dir} do
    write_meta!(dir)

    # 実装のエージェントが、中身をレビューの申告に書き換えても、実装の申告として読む
    write_json!(Path.join(dir, "meta/implement.agent.json"), %{@agent | "job_type" => "review"})

    RecordRuns.run(args(dir))

    result = dir |> Path.join("records.json") |> File.read!() |> JSON.decode!()
    assert [%{"job_type" => "implement", "turns" => 17}] = result["records"]
  end

  test "ジョブの情報がなければ、記録の行を作らない", %{tmp_dir: dir} do
    File.mkdir_p!(Path.join(dir, "meta"))

    RecordRuns.run(args(dir))

    result = dir |> Path.join("records.json") |> File.read!() |> JSON.decode!()
    assert result == %{"status" => "ok", "records" => [], "skipped" => [], "ignored" => []}
  end

  test "ジョブの情報のディレクトリがなければ、止める", %{tmp_dir: dir} do
    assert_raise Mix.Error, ~r/ディレクトリがない/, fn -> RecordRuns.run(args(dir)) end
  end

  test "形の違う入力があれば、ファイルの名前を添えて止める", %{tmp_dir: dir} do
    write_meta!(dir)

    bad =
      write_json!(Path.join(dir, "meta/bad.meta.json"), %{
        @implement_meta
        | "job_type" => "deploy"
      })

    assert_raise Mix.Error, ~r/bad\.meta\.json: meta\.job_type/, fn ->
      RecordRuns.run(args(dir))
    end

    File.rm!(bad)
    jobs = write_json!(Path.join(dir, "bad-jobs.json"), %{"jobs" => nil})
    assert_raise Mix.Error, ~r/bad-jobs\.json/, fn -> RecordRuns.run(args(dir, jobs: jobs)) end
  end

  test "入力のファイルが読めなければ、止める", %{tmp_dir: dir} do
    File.mkdir_p!(Path.join(dir, "meta"))
    missing = Path.join(dir, "missing.json")

    assert_raise Mix.Error, ~r/ファイルを読めない/, fn -> RecordRuns.run(args(dir, run: missing)) end
  end

  test "引数が足りなければ、使い方を示して止める" do
    assert_raise Mix.Error, ~r/--meta-dir/, fn -> RecordRuns.run(["--run", "run.json"]) end
  end
end
