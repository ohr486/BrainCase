defmodule Mix.Tasks.BrainCase.Factory.CountRecordsTest do
  use ExUnit.Case, async: false

  alias Mix.Tasks.BrainCase.Factory.CountRecords

  @moduletag :tmp_dir

  setup do
    # Mix.shell().info の出力を、テストの出力に混ぜない
    Mix.shell(Mix.Shell.Process)
    on_exit(fn -> Mix.shell(Mix.Shell.IO) end)
  end

  # 記録だけのブランチの実際の記録 (2027-01-01。工場の Issue #156 と PR #157)
  @implement ~s({"schema":1,"issue_number":156,"pr_number":157,"run_id":53112027648,"run_attempt":1,) <>
               ~s("job_type":"implement","result":"success","turns":16,"cost_usd":0.7851570999999999,) <>
               ~s("model":"claude-opus-5-5","started_at":"2027-01-01T08:18:05Z","finished_at":"2027-01-01T08:19:34Z"})
  @review ~s({"schema":1,"issue_number":156,"pr_number":157,"run_id":53112027648,"run_attempt":1,) <>
            ~s("job_type":"review","result":"success","turns":7,"cost_usd":0.5208968,) <>
            ~s("model":"claude-opus-5-5","started_at":"2027-01-01T08:19:57Z","finished_at":"2027-01-01T08:20:49Z"})
  @pull_request ~s({"schema":1,"issue_number":156,"pr_number":157,"merged":true,"fix_requests":0,) <>
                  ~s("human_pushes":0,"ready_at":"2027-01-01T08:17:33Z","opened_at":"2027-01-01T08:19:18Z",) <>
                  ~s("checks_passed_at":"2027-01-01T08:19:33Z","closed_at":"2027-01-01T08:23:34Z"})

  defp write_data(dir, files) do
    for {path, content} <- files do
      full_path = Path.join([dir, "data", path])
      File.mkdir_p!(Path.dirname(full_path))
      File.write!(full_path, content)
    end
  end

  defp run_task(dir, from \\ "2027-01-01T00:00:00Z", to \\ "2027-02-01T00:00:00Z") do
    output = Path.join(dir, "result.json")

    CountRecords.run([
      "--data-dir",
      Path.join(dir, "data"),
      "--from",
      from,
      "--to",
      to,
      "--output",
      output
    ])

    output |> File.read!() |> JSON.decode!()
  end

  test "実際の記録を数え、#144 で手で数えた値と合う", %{tmp_dir: dir} do
    write_data(dir, %{
      "factory/agent_runs/2027-01.jsonl" => @implement <> "\n" <> @review <> "\n",
      "factory/pull_requests/2027-01.jsonl" => @pull_request <> "\n"
    })

    result = run_task(dir)

    assert %{
             "status" => "ok",
             "period" => %{"from" => "2027-01-01T00:00:00Z", "to" => "2027-02-01T00:00:00Z"},
             "releases" => 0,
             "incidents" => 0,
             "intervention" => %{"works" => 1, "intervened" => 0, "rate" => +0.0, "pending" => 0},
             "auto_updates" => 1,
             "merged" => 1,
             "merged_without_fix_rate" => 1.0,
             "ignored" => []
           } = result

    assert %{"runs" => 2, "unknown" => 0, "total_usd" => total} = result["cost"]
    assert_in_delta total, 1.306, 0.001

    assert result["lead_time"]["until_pr"] == %{
             "count" => 1,
             "median_seconds" => 105.0,
             "max_seconds" => 105
           }

    assert_received {:mix_shell, :info, ["count records: ok"]}
  end

  test "記録がない期間は、数が 0 で、割合は null になる", %{tmp_dir: dir} do
    write_data(dir, %{"factory/agent_runs/2027-01.jsonl" => @implement <> "\n"})

    result = run_task(dir, "2026-12-01T00:00:00Z", "2027-01-01T00:00:00Z")

    assert %{
             "intervention" => %{"works" => 0, "rate" => nil, "pending" => 0},
             "auto_updates" => 0,
             "merged_without_fix_rate" => nil,
             "cost" => %{"total_usd" => 0, "runs" => 0, "unknown" => 0}
           } = result
  end

  test "記録のディレクトリがなければ、どれも 0 と数える", %{tmp_dir: dir} do
    assert %{"intervention" => %{"works" => 0}, "ignored" => []} = run_task(dir)
  end

  test "月をまたいだ記録のファイルを、すべて読む", %{tmp_dir: dir} do
    # 1月に終わった実装の PR が、2月に閉じた
    closed_in_february =
      String.replace(@pull_request, "2027-01-01T08:23:34Z", "2027-02-01T00:00:00Z")

    write_data(dir, %{
      "factory/agent_runs/2027-01.jsonl" => @implement <> "\n",
      "factory/pull_requests/2027-02.jsonl" => closed_in_february <> "\n"
    })

    assert %{"intervention" => %{"works" => 0, "pending" => 0}} = run_task(dir)

    assert %{"intervention" => %{"works" => 1, "intervened" => 0}} =
             run_task(dir, "2027-02-01T00:00:00Z", "2027-03-01T00:00:00Z")
  end

  test "壊れた行と、記録の形の版が知らない値の行は、数えずに、ファイルと行の番号を出す", %{tmp_dir: dir} do
    write_data(dir, %{
      "factory/agent_runs/2027-01.jsonl" => "{壊れている\n" <> @implement <> "\n",
      "factory/pull_requests/2027-01.jsonl" =>
        String.replace(@pull_request, ~s("schema":1), ~s("schema":2)) <> "\n"
    })

    result = run_task(dir)

    assert [
             %{"file" => "factory/agent_runs/2027-01.jsonl", "line" => 1},
             %{"file" => "factory/pull_requests/2027-01.jsonl", "line" => 1}
           ] = result["ignored"]

    # PR の記録を数えなかったので、実装の作業は結果待ちになる
    assert %{"intervention" => %{"works" => 0, "pending" => 1}} = result
    assert_received {:mix_shell, :info, ["count records: ok"]}
    assert_received {:mix_shell, :info, ["数えなかった行が 2 つある (結果の ignored を見る)"]}
  end

  test "記録のファイルのほかのファイル (.jsonl でないもの) は読まない", %{tmp_dir: dir} do
    write_data(dir, %{"factory/agent_runs/README.md" => "# 説明\n"})
    assert %{"ignored" => []} = run_task(dir)
  end

  test "期間の時刻の形が違うか、始まりが終わりより後なら、止める", %{tmp_dir: dir} do
    assert_raise Mix.Error, ~r/--from/, fn ->
      run_task(dir, "2027-01-01", "2027-02-01T00:00:00Z")
    end

    assert_raise Mix.Error, ~r/--to/, fn ->
      run_task(dir, "2027-01-01T00:00:00Z", "2027-02-01T09:00:00+09:00")
    end

    assert_raise Mix.Error, ~r/--from が --to より前ではない/, fn ->
      run_task(dir, "2027-02-01T00:00:00Z", "2027-01-01T00:00:00Z")
    end
  end

  test "要る引数がなければ、止める", %{tmp_dir: dir} do
    assert_raise Mix.Error, ~r/--data-dir/, fn ->
      CountRecords.run(["--output", Path.join(dir, "o.json")])
    end
  end
end
