defmodule Mix.Tasks.BrainCase.Factory.RecordPullRequestTest do
  use ExUnit.Case, async: false

  alias Mix.Tasks.BrainCase.Factory.RecordPullRequest

  @moduletag :tmp_dir

  setup do
    # Mix.shell().info の出力を、テストの出力に混ぜない
    Mix.shell(Mix.Shell.Process)
    on_exit(fn -> Mix.shell(Mix.Shell.IO) end)
  end

  @pull %{
    "number" => 34,
    "user" => %{"login" => "braincase-factory[bot]"},
    "head" => %{"ref" => "claude/issue-12-x"},
    "merged_at" => "2027-01-02T00:00:00Z",
    "created_at" => "2027-01-01T01:00:00Z",
    "closed_at" => "2027-01-02T00:00:00Z"
  }

  defp inputs do
    %{
      pull: @pull,
      issue_events: [
        %{
          "event" => "labeled",
          "label" => %{"name" => "factory:ready"},
          "created_at" => "2027-01-01T00:00:00Z"
        }
      ],
      comments: [
        %{
          "body" => "@braincase-factory 直して",
          "user" => %{"type" => "User"},
          "author_association" => "OWNER",
          "created_at" => "2027-01-01T02:00:00Z"
        }
      ],
      commits: [
        %{"author" => %{"login" => "braincase-factory[bot]"}},
        %{"author" => %{"login" => "ohr486"}}
      ],
      rules: [
        %{
          "type" => "required_status_checks",
          "parameters" => %{"required_status_checks" => [%{"context" => "gitleaks"}]}
        }
      ],
      check_runs: [
        %{
          "name" => "gitleaks",
          "conclusion" => "success",
          "completed_at" => "2027-01-01T01:10:00Z"
        }
      ]
    }
  end

  defp run_task(dir, overrides \\ %{}) do
    args =
      inputs()
      |> Map.merge(overrides)
      |> Enum.flat_map(fn {key, value} ->
        path = Path.join(dir, "#{key}.json")
        File.write!(path, JSON.encode!(value))
        ["--" <> String.replace(Atom.to_string(key), "_", "-"), path]
      end)

    output = Path.join(dir, "records.json")
    RecordPullRequest.run(args ++ ["--output", output])
    output |> File.read!() |> JSON.decode!()
  end

  test "閉じた工場の PR の記録の行を書く", %{tmp_dir: dir} do
    assert run_task(dir) == %{
             "status" => "ok",
             "records" => [
               %{
                 "schema" => 1,
                 "issue_number" => 12,
                 "pr_number" => 34,
                 "merged" => true,
                 "fix_requests" => 1,
                 "human_pushes" => 1,
                 "ready_at" => "2027-01-01T00:00:00Z",
                 "opened_at" => "2027-01-01T01:00:00Z",
                 "checks_passed_at" => "2027-01-01T01:10:00Z",
                 "closed_at" => "2027-01-02T00:00:00Z"
               }
             ]
           }

    assert_received {:mix_shell, :info, ["record pull request: ok"]}
  end

  test "記録しない PR は、skipped と理由を書く", %{tmp_dir: dir} do
    result = run_task(dir, %{pull: %{@pull | "user" => %{"login" => "ohr486"}}})

    assert result == %{"status" => "skipped", "reason" => "工場の PR ではない", "records" => []}
  end

  test "形の違う入力があれば、ファイルの名前を添えて止める", %{tmp_dir: dir} do
    assert_raise Mix.Error, ~r/comments\.json: comments/, fn ->
      run_task(dir, %{comments: %{}})
    end
  end

  test "引数が足りなければ、使い方を示して止める" do
    assert_raise Mix.Error, ~r/--check-runs/, fn ->
      RecordPullRequest.run(["--pull", "pull.json"])
    end
  end
end
