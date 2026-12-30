defmodule Mix.Tasks.BrainCase.Factory.CheckChecklistTest do
  use ExUnit.Case, async: false

  alias BrainCase.Factory.IssueChecklist
  alias Mix.Tasks.BrainCase.Factory.CheckChecklist

  @moduletag :tmp_dir

  setup do
    # Mix.shell().info の出力を、テストの出力に混ぜない
    Mix.shell(Mix.Shell.Process)
    on_exit(fn -> Mix.shell(Mix.Shell.IO) end)
  end

  defp run_task(dir, event) do
    path = Path.join(dir, "event.json")
    File.write!(path, JSON.encode!(event))
    output = Path.join(dir, "result.json")
    CheckChecklist.run(["--event", path, "--output", output])
    output |> File.read!() |> JSON.decode!()
  end

  defp closed(body),
    do: %{"action" => "closed", "issue" => %{"body" => body, "state_reason" => "completed"}}

  test "埋めていないチェックボックスがあれば、incomplete とコメントを書く", %{tmp_dir: dir} do
    result = run_task(dir, closed("### 終わりの条件\n- [x] a\n- [ ] b"))

    assert result["status"] == "incomplete"
    assert String.starts_with?(result["comment"], IssueChecklist.marker())
    assert result["comment"] =~ "`終わりの条件` に 1 つ"
  end

  test "すべて埋まっていれば、complete とコメントを書く", %{tmp_dir: dir} do
    result = run_task(dir, closed("- [x] a"))

    assert result["status"] == "complete"
    assert result["comment"] =~ "すべて埋まりました"
  end

  test "見ない Issue は、skipped と理由を書く", %{tmp_dir: dir} do
    result = run_task(dir, %{"action" => "opened", "issue" => %{"body" => "- [ ] a"}})

    assert result["status"] == "skipped"
    assert result["reason"] =~ "opened"
  end

  test "--event か --output がなければ、使い方を示して止める" do
    assert_raise Mix.Error, ~r/--event と --output が要る/, fn -> CheckChecklist.run([]) end
  end

  test "知らない引数があれば、止める" do
    assert_raise Mix.Error, ~r/知らない引数/, fn -> CheckChecklist.run(["--nope", "x"]) end
  end

  test "イベントのファイルが読めなければ、止める", %{tmp_dir: dir} do
    missing = Path.join(dir, "missing.json")
    output = Path.join(dir, "result.json")

    assert_raise Mix.Error, ~r/読めない/, fn ->
      CheckChecklist.run(["--event", missing, "--output", output])
    end
  end

  test "イベントが壊れていれば、止める", %{tmp_dir: dir} do
    path = Path.join(dir, "event.json")
    File.write!(path, "{")
    output = Path.join(dir, "result.json")

    assert_raise Mix.Error, ~r/JSON/, fn ->
      CheckChecklist.run(["--event", path, "--output", output])
    end
  end
end
