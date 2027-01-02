defmodule Mix.Tasks.BrainCase.Factory.CountActivityTest do
  use ExUnit.Case, async: false

  alias Mix.Tasks.BrainCase.Factory.CountActivity

  @moduletag :tmp_dir

  setup do
    # Mix.shell().info の出力を、テストの出力に混ぜない
    Mix.shell(Mix.Shell.Process)
    on_exit(fn -> Mix.shell(Mix.Shell.IO) end)
  end

  defp row(fields) do
    %{
      "schema" => 1,
      "event_id" => "issue_opened:1",
      "event" => "issue_opened",
      "kind" => "issue",
      "number" => 1,
      "actor_role" => "human",
      "work_issue" => 1,
      "worker" => "factory",
      "label" => nil,
      "review_state" => nil,
      "occurred_at" => "2027-01-10T00:00:00Z"
    }
    |> Map.merge(fields)
    |> JSON.encode!()
  end

  defp write_data(dir, files) do
    for {path, content} <- files do
      full_path = Path.join([dir, "data", path])
      File.mkdir_p!(Path.dirname(full_path))
      File.write!(full_path, content)
    end
  end

  defp run_task(dir, from \\ "2027-01-01T00:00:00Z", to \\ "2027-02-01T00:00:00Z") do
    output = Path.join(dir, "result.json")

    CountActivity.run([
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

  test "月ごとのファイルをすべて読み、期間の中を数えて、結果の JSON に書く", %{tmp_dir: dir} do
    write_data(dir, %{
      # 期間の前の月に、工場が実装を始めてよい印の最初の1回がある
      "activity/events/2026-12.jsonl" =>
        row(%{
          "event_id" => "label_added:1",
          "event" => "label_added",
          "label" => "factory:ready",
          "occurred_at" => "2026-12-31T00:00:00Z"
        }) <> "\n",
      "activity/events/2027-01.jsonl" =>
        row(%{}) <>
          "\n" <>
          row(%{
            "event_id" => "label_added:2",
            "event" => "label_added",
            "label" => "factory:ready"
          }) <> "\n"
    })

    result = run_task(dir)

    assert %{
             "status" => "ok",
             "period" => %{"from" => "2027-01-01T00:00:00Z", "to" => "2027-02-01T00:00:00Z"},
             "issues_opened" => %{
               "total" => 1,
               "by" => [%{"actor_role" => "human", "worker" => "factory", "count" => 1}]
             },
             "pull_requests" => %{"opened" => 0, "merged" => 0},
             "reviews" => %{"submitted" => 0, "factory" => 0},
             "factory_interventions" => %{
               "total" => 1,
               "by" => [%{"event" => "label_added", "count" => 1}]
             },
             "ignored" => []
           } = result

    assert_received {:mix_shell, :info, ["count activity: ok"]}
  end

  test "記録のディレクトリがなければ、どれも 0 と数える", %{tmp_dir: dir} do
    assert %{"issues_opened" => %{"total" => 0}, "ignored" => []} = run_task(dir)
  end

  test "壊れた行と、記録の形の表にない値の行は、数えずに、ファイルと行の番号を出す", %{tmp_dir: dir} do
    write_data(dir, %{
      "activity/events/2027-01.jsonl" =>
        "{\n" <> row(%{"event" => "issue_transferred"}) <> "\n" <> row(%{}) <> "\n"
    })

    result = run_task(dir)

    assert result["issues_opened"]["total"] == 1

    assert [
             %{"file" => "activity/events/2027-01.jsonl", "line" => 1},
             %{"file" => "activity/events/2027-01.jsonl", "line" => 2}
           ] = result["ignored"]

    assert_received {:mix_shell, :info, ["数えなかった行が 2 つある (結果の ignored を見る)"]}
  end

  test "期間の時刻の形が違うか、始まりが終わりより後なら、止める", %{tmp_dir: dir} do
    assert_raise Mix.Error, ~r/--from が UTC の時刻/, fn ->
      run_task(dir, "2027-01-01", "2027-02-01T00:00:00Z")
    end

    assert_raise Mix.Error, ~r/--from が --to より前ではない/, fn ->
      run_task(dir, "2027-02-01T00:00:00Z", "2027-01-01T00:00:00Z")
    end
  end

  test "要る引数がなければ、止める", %{tmp_dir: dir} do
    assert_raise Mix.Error, ~r/--data-dir/, fn ->
      CountActivity.run(["--output", Path.join(dir, "o.json")])
    end
  end
end
