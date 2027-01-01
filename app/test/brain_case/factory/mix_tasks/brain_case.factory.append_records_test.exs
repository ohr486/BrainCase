defmodule Mix.Tasks.BrainCase.Factory.AppendRecordsTest do
  use ExUnit.Case, async: false

  alias BrainCase.Factory.Record
  alias Mix.Tasks.BrainCase.Factory.AppendRecords

  @moduletag :tmp_dir

  setup do
    # Mix.shell().info の出力を、テストの出力に混ぜない
    Mix.shell(Mix.Shell.Process)
    on_exit(fn -> Mix.shell(Mix.Shell.IO) end)
  end

  defp record(overrides) do
    Map.merge(
      %{
        "schema" => 1,
        "issue_number" => 12,
        "pr_number" => 34,
        "run_id" => 100,
        "run_attempt" => 1,
        "job_type" => "implement",
        "result" => "success",
        "turns" => nil,
        "cost_usd" => nil,
        "model" => nil,
        "started_at" => "2027-01-01T00:00:00Z",
        "finished_at" => "2027-01-01T00:20:00Z"
      },
      overrides
    )
  end

  defp run_task(dir, records, kind \\ "agent_runs") do
    input = Path.join(dir, "records.json")
    File.write!(input, JSON.encode!(%{"status" => "ok", "records" => records}))
    output = Path.join(dir, "result.json")

    AppendRecords.run([
      "--kind",
      kind,
      "--records",
      input,
      "--data-dir",
      Path.join(dir, "data"),
      "--output",
      output
    ])

    output |> File.read!() |> JSON.decode!()
  end

  defp data_file(dir, path), do: dir |> Path.join("data") |> Path.join(path)

  test "月ごとのファイルを作って書き足し、同じ行は2回書かない", %{tmp_dir: dir} do
    january = record(%{})
    february = record(%{"run_id" => 200, "finished_at" => "2027-02-01T00:00:00Z"})

    assert run_task(dir, [january, february]) == %{
             "status" => "appended",
             "appended" => 2,
             "files" => ["factory/agent_runs/2027-01.jsonl", "factory/agent_runs/2027-02.jsonl"]
           }

    assert File.read!(data_file(dir, "factory/agent_runs/2027-01.jsonl")) ==
             Record.encode(:agent_runs, january) <> "\n"

    assert_received {:mix_shell, :info, ["append records: appended"]}

    review = record(%{"job_type" => "review"})

    assert run_task(dir, [january, review]) == %{
             "status" => "appended",
             "appended" => 1,
             "files" => ["factory/agent_runs/2027-01.jsonl"]
           }

    assert File.read!(data_file(dir, "factory/agent_runs/2027-01.jsonl")) ==
             Record.encode(:agent_runs, january) <>
               "\n" <> Record.encode(:agent_runs, review) <> "\n"

    assert run_task(dir, [january, review, february]) == %{
             "status" => "unchanged",
             "appended" => 0,
             "files" => []
           }

    assert run_task(dir, []) == %{"status" => "unchanged", "appended" => 0, "files" => []}
  end

  test "今のファイルの終わりに改行がなければ、足してから書く", %{tmp_dir: dir} do
    path = data_file(dir, "factory/agent_runs/2027-01.jsonl")
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, Record.encode(:agent_runs, record(%{})))

    run_task(dir, [record(%{"run_id" => 200})])

    assert path |> File.read!() |> String.split("\n") |> length() == 3
    assert path |> File.read!() |> String.ends_with?("\n")
  end

  test "空のファイルには、そのまま書く", %{tmp_dir: dir} do
    path = data_file(dir, "factory/agent_runs/2027-01.jsonl")
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, "")

    run_task(dir, [record(%{})])

    assert File.read!(path) == Record.encode(:agent_runs, record(%{})) <> "\n"
  end

  test "今のファイルの行が読めなければ、どのファイルにも書かずに止める", %{tmp_dir: dir} do
    broken = data_file(dir, "factory/agent_runs/2027-02.jsonl")
    File.mkdir_p!(Path.dirname(broken))
    File.write!(broken, "not json\n")
    february = record(%{"run_id" => 200, "finished_at" => "2027-02-01T00:00:00Z"})

    assert_raise Mix.Error, ~r/2027-02\.jsonl: 記録のファイルの 1 行目/, fn ->
      run_task(dir, [record(%{}), february])
    end

    refute File.exists?(data_file(dir, "factory/agent_runs/2027-01.jsonl"))
  end

  test "形の違う記録や、知らない種類は、止める", %{tmp_dir: dir} do
    assert_raise Mix.Error, ~r/agent_runs の記録の形ではない/, fn -> run_task(dir, [%{"schema" => 1}]) end

    assert_raise Mix.Error, ~r/agent_runs、pull_requests、activity_events のどれでもない/, fn ->
      run_task(dir, [], "other")
    end
  end

  test "記録の行の JSON に records の配列がなければ、止める", %{tmp_dir: dir} do
    input = Path.join(dir, "records.json")
    File.write!(input, JSON.encode!(%{"status" => "skipped"}))

    assert_raise Mix.Error, ~r/records の配列がない/, fn ->
      AppendRecords.run([
        "--kind",
        "pull_requests",
        "--records",
        input,
        "--data-dir",
        dir,
        "--output",
        "x"
      ])
    end
  end

  test "引数が足りなければ、使い方を示して止める" do
    assert_raise Mix.Error, ~r/--data-dir/, fn -> AppendRecords.run(["--kind", "agent_runs"]) end
  end
end
