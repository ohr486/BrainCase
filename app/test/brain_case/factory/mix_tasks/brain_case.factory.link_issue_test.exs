defmodule Mix.Tasks.BrainCase.Factory.LinkIssueTest do
  use ExUnit.Case, async: false

  alias Mix.Tasks.BrainCase.Factory.LinkIssue

  @moduletag :tmp_dir

  setup do
    # Mix.shell().info の出力を、テストの出力に混ぜない
    Mix.shell(Mix.Shell.Process)
    on_exit(fn -> Mix.shell(Mix.Shell.IO) end)
  end

  defp run_task(dir, login, head_ref, body) do
    event = Path.join(dir, "event.json")

    pull = %{"user" => %{"login" => login}, "head" => %{"ref" => head_ref}, "body" => body}
    File.write!(event, JSON.encode!(%{"action" => "closed", "pull_request" => pull}))
    output = Path.join(dir, "link.json")

    LinkIssue.run(["--event", event, "--output", output])

    output |> File.read!() |> JSON.decode!()
  end

  test "工場の PR は、ブランチの名前の番号を found で書く", %{tmp_dir: dir} do
    result = run_task(dir, "braincase-factory[bot]", "claude/issue-54-x", nil)

    assert result == %{"status" => "found", "factory" => true, "number" => 54, "reason" => nil}
    assert_received {:mix_shell, :info, ["link issue: found"]}
  end

  test "人の PR は、本文の行の番号を書く。決められなければ none と理由を書く", %{tmp_dir: dir} do
    assert %{"status" => "found", "factory" => false, "number" => 201} =
             run_task(dir, "someone", "feat/201-x", "Issue: #201")

    assert %{"status" => "none", "factory" => false, "number" => nil, "reason" => reason} =
             run_task(dir, "someone", "feat/201-x", "Issue: #1\nIssue: #2")

    assert reason =~ "2 個"
  end

  test "要る引数がなければ、使い方を示して止める" do
    assert_raise Mix.Error, ~r/--event と --output が要る/, fn ->
      LinkIssue.run(["--event", "e.json"])
    end
  end

  test "イベントの形が違えば、止める", %{tmp_dir: dir} do
    event = Path.join(dir, "event.json")
    File.write!(event, JSON.encode!(%{"action" => "closed"}))

    assert_raise Mix.Error, ~r/pull_request/, fn ->
      LinkIssue.run(["--event", event, "--output", Path.join(dir, "r.json")])
    end
  end
end
