defmodule Mix.Tasks.BrainCase.Factory.FillChecklistTest do
  use ExUnit.Case, async: false

  alias BrainCase.Factory.ChecklistFill
  alias Mix.Tasks.BrainCase.Factory.FillChecklist

  @moduletag :tmp_dir

  setup do
    # Mix.shell().info の出力を、テストの出力に混ぜない
    Mix.shell(Mix.Shell.Process)
    on_exit(fn -> Mix.shell(Mix.Shell.IO) end)
  end

  defp run_task(dir, pull_request, issue_body) do
    event = Path.join(dir, "event.json")
    File.write!(event, JSON.encode!(%{"action" => "closed", "pull_request" => pull_request}))
    issue = Path.join(dir, "issue.json")
    File.write!(issue, JSON.encode!(%{"number" => 54, "body" => issue_body}))
    output = Path.join(dir, "result.json")
    body = Path.join(dir, "body.txt")

    FillChecklist.run([
      "--event",
      event,
      "--issue",
      issue,
      "--output",
      output,
      "--output-body",
      body
    ])

    {output |> File.read!() |> JSON.decode!(), body}
  end

  defp merged(body), do: %{"number" => 70, "merged" => true, "body" => body}

  test "すべて埋まれば、complete と数とコメントを書き、埋めた本文を書く", %{tmp_dir: dir} do
    {result, body} = run_task(dir, merged("- [x] a\n- [x] b → 該当なし: なし"), "- [ ] a\n- [ ] b")

    assert result["status"] == "complete"
    assert result["filled"] == 2
    assert result["not_applicable"] == 1
    assert result["remaining"] == 0
    assert String.starts_with?(result["comment"], ChecklistFill.marker())
    assert File.read!(body) == "- [x] a\n- [x] b → 該当なし (PR #70 を参照)"
  end

  test "残りがあれば、incomplete を書く", %{tmp_dir: dir} do
    {result, body} = run_task(dir, merged("- [x] a"), "- [ ] a\n- [ ] b")

    assert result["status"] == "incomplete"
    assert result["remaining"] == 1
    assert File.read!(body) == "- [x] a\n- [ ] b"
  end

  test "マージされていない PR は、skipped と理由を書き、本文は書かない", %{tmp_dir: dir} do
    {result, body} = run_task(dir, %{merged("- [x] a") | "merged" => false}, "- [ ] a")

    assert result["status"] == "skipped"
    assert result["reason"] =~ "マージされていない"
    refute File.exists?(body)
  end

  test "要る引数がなければ、使い方を示して止める" do
    assert_raise Mix.Error, ~r/--event と --issue と --output と --output-body が要る/, fn ->
      FillChecklist.run(["--event", "e.json"])
    end
  end

  test "Issue のファイルが読めなければ、止める", %{tmp_dir: dir} do
    event = Path.join(dir, "event.json")
    File.write!(event, JSON.encode!(%{"pull_request" => merged("")}))
    args = ["--event", event, "--issue", Path.join(dir, "missing.json")]

    assert_raise Mix.Error, ~r/missing\.json: ファイルを読めない/, fn ->
      FillChecklist.run(args ++ ["--output", Path.join(dir, "r.json"), "--output-body", "b.txt"])
    end
  end
end
