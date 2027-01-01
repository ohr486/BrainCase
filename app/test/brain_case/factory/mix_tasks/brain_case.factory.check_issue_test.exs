defmodule Mix.Tasks.BrainCase.Factory.CheckIssueTest do
  use ExUnit.Case, async: false

  alias BrainCase.Factory.IssueCheck.Comment
  alias BrainCase.Factory.Test.IssueTemplates
  alias Mix.Tasks.BrainCase.Factory.CheckIssue

  @moduletag :tmp_dir

  setup do
    # Mix.shell().info の出力を、テストの出力に混ぜない
    Mix.shell(Mix.Shell.Process)
    on_exit(fn -> Mix.shell(Mix.Shell.IO) end)
  end

  defp write_event(dir, issue) do
    path = Path.join(dir, "event.json")
    File.write!(path, JSON.encode!(%{"action" => "opened", "issue" => issue}))
    path
  end

  defp run_task(dir, issue) do
    event = write_event(dir, issue)
    output = Path.join(dir, "result.json")
    CheckIssue.run(["--event", event, "--output", output, "--templates", IssueTemplates.dir()])
    output |> File.read!() |> JSON.decode!()
  end

  test "欠けた Issue は、incomplete とコメントを書く", %{tmp_dir: dir} do
    result =
      run_task(dir, %{
        "body" => "### 目的\n\nx",
        "labels" => [%{"name" => "type:task"}],
        "created_at" => "2026-12-29T00:00:00Z"
      })

    assert result["status"] == "incomplete"
    assert String.starts_with?(result["comment"], Comment.marker())
    assert result["comment"] =~ "「終わりの条件」の見出しがない"
    assert result["worker_label"] == nil
    assert_received {:mix_shell, :info, [message]}
    assert message =~ "incomplete"
  end

  test "そろった Issue は、complete とそろったときのコメントを書く", %{tmp_dir: dir} do
    result =
      run_task(dir, %{
        "body" => IssueTemplates.audit_failure_issue_body(),
        "labels" => [%{"name" => "type:task"}],
        "created_at" => "2026-12-29T00:00:00Z"
      })

    assert result["status"] == "complete"
    assert result["comment"] =~ "そろいました"
    assert result["worker_label"] == "worker:local-agent"
  end

  test "#16 より前の Issue は、skipped と理由を書き、コメントは書かない", %{tmp_dir: dir} do
    result =
      run_task(dir, %{"body" => "", "labels" => [], "created_at" => "2026-12-27T05:15:26Z"})

    assert result["status"] == "skipped"
    assert result["reason"] =~ "2026-12-27T17:14:37Z"
    refute Map.has_key?(result, "comment")
    refute Map.has_key?(result, "worker_label")
  end

  test "欠けがあっても、作業者の欄が埋まっていれば、作業者のラベルを書く", %{tmp_dir: dir} do
    result =
      run_task(dir, %{
        "body" => "### 目的\n\nx\n\n### 作業者\n\n人 (worker:human)",
        "labels" => [%{"name" => "type:task"}],
        "created_at" => "2026-12-29T00:00:00Z"
      })

    assert result["status"] == "incomplete"
    assert result["worker_label"] == "worker:human"
  end

  test "--event か --output がなければ、使い方を示して止まる" do
    assert_raise Mix.Error, ~r/--event/, fn -> CheckIssue.run(["--output", "x.json"]) end
  end

  test "知らない引数があれば、止まる" do
    assert_raise Mix.Error, ~r/--evnt/, fn ->
      CheckIssue.run(["--evnt", "e.json", "--output", "x.json"])
    end
  end

  test "イベントのファイルがなければ、止まる", %{tmp_dir: dir} do
    assert_raise Mix.Error, ~r/missing\.json/, fn ->
      CheckIssue.run([
        "--event",
        Path.join(dir, "missing.json"),
        "--output",
        Path.join(dir, "o.json")
      ])
    end
  end

  test "イベントが読めなければ、止まる", %{tmp_dir: dir} do
    event = Path.join(dir, "event.json")
    File.write!(event, "{")

    assert_raise Mix.Error, ~r/JSON/, fn ->
      CheckIssue.run(["--event", event, "--output", Path.join(dir, "o.json")])
    end
  end

  test "テンプレートが読めなければ、止まる", %{tmp_dir: dir} do
    event =
      write_event(dir, %{"body" => "", "labels" => [], "created_at" => "2026-12-29T00:00:00Z"})

    assert_raise Mix.Error, ~r/nonexistent/, fn ->
      CheckIssue.run([
        "--event",
        event,
        "--output",
        Path.join(dir, "o.json"),
        "--templates",
        "/nonexistent"
      ])
    end
  end
end
