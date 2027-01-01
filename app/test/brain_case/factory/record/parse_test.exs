defmodule BrainCase.Factory.Record.ParseTest do
  @moduledoc false
  # 記録の入力 (GitHub の REST API の JSON と、工場のワークフローが書く JSON) を、境界で構造体にするテスト
  use ExUnit.Case, async: true

  alias BrainCase.Factory.Record.GitHub.Artifact
  alias BrainCase.Factory.Record.GitHub.CheckRun
  alias BrainCase.Factory.Record.GitHub.Comment
  alias BrainCase.Factory.Record.GitHub.Commit
  alias BrainCase.Factory.Record.GitHub.Job
  alias BrainCase.Factory.Record.GitHub.LabelEvent
  alias BrainCase.Factory.Record.GitHub.PullRequest
  alias BrainCase.Factory.Record.GitHub.RequiredCheck
  alias BrainCase.Factory.Record.GitHub.Step
  alias BrainCase.Factory.Record.GitHub.WorkflowRun
  alias BrainCase.Factory.Record.Input
  alias BrainCase.Factory.Record.Workflow.AgentReport
  alias BrainCase.Factory.Record.Workflow.JobInfo

  defp encode(value), do: JSON.encode!(value)

  describe "ワークフローの実行の試行" do
    test "実行の ID と試行の番号と、試行が始まった時刻を読む" do
      json =
        encode(%{
          "id" => 100,
          "run_attempt" => 2,
          "run_started_at" => "2027-01-01T00:00:00Z",
          "name" => "Factory"
        })

      assert WorkflowRun.parse(json) ==
               {:ok, %WorkflowRun{id: 100, attempt: 2, started_at: ~U[2027-01-01 00:00:00Z]}}
    end

    test "JSON でない、オブジェクトでない、ID や時刻がないときは、エラーにする" do
      assert {:error, message} = WorkflowRun.parse("not json")
      assert message =~ "run"
      assert {:error, _message} = WorkflowRun.parse("[]")
      assert {:error, message} = WorkflowRun.parse(encode(%{"run_attempt" => 1}))
      assert message =~ "run.id"
      assert {:error, _message} = WorkflowRun.parse(encode(%{"id" => 0, "run_attempt" => 1}))
      assert {:error, message} = WorkflowRun.parse(encode(%{"id" => 1, "run_attempt" => 1}))
      assert message =~ "run.run_started_at"
    end
  end

  describe "ジョブの一覧" do
    test "ジョブと step の結果と時刻を読む" do
      json =
        encode(%{
          "total_count" => 1,
          "jobs" => [
            %{
              "name" => "review / review",
              "conclusion" => "success",
              "started_at" => "2026-12-31T23:59:30Z",
              "completed_at" => "2027-01-01T00:25:00Z",
              "steps" => [
                %{
                  "name" => "Review the pull request",
                  "conclusion" => "success",
                  "started_at" => "2027-01-01T00:00:00.000+09:00",
                  "completed_at" => "2027-01-01T00:20:00Z"
                }
              ]
            },
            %{"name" => "implement", "conclusion" => nil, "completed_at" => nil}
          ]
        })

      assert {:ok, [review, implement]} = Job.parse_list(json)
      assert review.name == "review / review"
      assert review.started_at == ~U[2026-12-31 23:59:30Z]
      assert review.completed_at == ~U[2027-01-01 00:25:00Z]

      assert review.steps == [
               %Step{
                 name: "Review the pull request",
                 conclusion: "success",
                 started_at: ~U[2026-12-31 15:00:00Z],
                 completed_at: ~U[2027-01-01 00:20:00Z]
               }
             ]

      assert implement == %Job{
               name: "implement",
               conclusion: nil,
               started_at: nil,
               completed_at: nil,
               steps: []
             }
    end

    test "形の違うジョブは、どこが違うかを示してエラーにする" do
      assert {:error, message} = Job.parse_list(encode(%{"jobs" => "x"}))
      assert message =~ "jobs.jobs が配列ではない"

      assert {:error, message} =
               Job.parse_list(encode(%{"jobs" => [%{"name" => "a"}, %{"name" => 1}]}))

      assert message =~ "jobs[1].name"

      bad_step = %{"name" => "a", "steps" => [%{"name" => "s", "started_at" => "yesterday"}]}
      assert {:error, message} = Job.parse_list(encode(%{"jobs" => [bad_step]}))
      assert message =~ "jobs[0].steps[0].started_at"

      assert {:error, message} =
               Job.parse_list(encode(%{"jobs" => [%{"name" => "a", "started_at" => 1}]}))

      assert message =~ "jobs[0].started_at"
    end
  end

  describe "artifact の一覧" do
    test "名前とできた時刻を読む" do
      json =
        encode(%{
          "artifacts" => [
            %{
              "id" => 1,
              "name" => "factory-record-1-implement-job-info",
              "created_at" => "2026-12-31T23:59:50Z",
              "expired" => false
            }
          ]
        })

      assert Artifact.parse_list(json) ==
               {:ok,
                [
                  %Artifact{
                    name: "factory-record-1-implement-job-info",
                    created_at: ~U[2026-12-31 23:59:50Z]
                  }
                ]}
    end

    test "形の違う artifact は、どこが違うかを示してエラーにする" do
      assert {:error, message} = Artifact.parse_list(encode(%{"artifacts" => nil}))
      assert message =~ "artifacts.artifacts が配列ではない"

      assert {:error, message} =
               Artifact.parse_list(encode(%{"artifacts" => [%{"name" => "a"}]}))

      assert message =~ "artifacts[0].created_at"
    end
  end

  describe "PR" do
    @pull %{
      "number" => 34,
      "user" => %{"login" => "braincase-factory[bot]"},
      "head" => %{"ref" => "claude/issue-12-x"},
      "merged_at" => "2027-01-02T00:00:00Z",
      "created_at" => "2027-01-01T01:00:00Z",
      "closed_at" => "2027-01-02T00:00:00Z"
    }

    test "PR の番号、作り手、ブランチ、マージしたか、作った時刻と閉じた時刻を読む" do
      assert PullRequest.parse(encode(@pull)) ==
               {:ok,
                %PullRequest{
                  number: 34,
                  author: "braincase-factory[bot]",
                  head_ref: "claude/issue-12-x",
                  merged: true,
                  created_at: ~U[2027-01-01 01:00:00Z],
                  closed_at: ~U[2027-01-02 00:00:00Z]
                }}

      open = %{@pull | "closed_at" => nil, "merged_at" => nil, "user" => %{}}

      assert {:ok, %PullRequest{closed_at: nil, author: nil, merged: false}} =
               PullRequest.parse(encode(open))
    end

    test "PR の一覧を読む" do
      second = %{@pull | "number" => 35, "user" => nil, "merged_at" => nil}

      assert {:ok,
              [
                %PullRequest{number: 34, merged: true},
                %PullRequest{number: 35, author: nil, merged: false}
              ]} =
               PullRequest.parse_list(encode([@pull, second]))
    end

    test "形の違う値は、エラーにする" do
      assert {:error, _message} = PullRequest.parse(encode(%{@pull | "merged_at" => "yes"}))
      assert {:error, _message} = PullRequest.parse(encode(Map.delete(@pull, "created_at")))
      assert {:error, _message} = PullRequest.parse(encode(%{@pull | "head" => %{"ref" => nil}}))
      assert {:error, _message} = PullRequest.parse("[]")
      assert {:error, message} = PullRequest.parse_list(encode(%{}))
      assert message =~ "pulls"

      assert {:error, message} =
               PullRequest.parse_list(encode([%{"number" => 1, "head" => "x"}]))

      assert message =~ "pulls[0].head"
    end
  end

  describe "PR と Issue の出来事" do
    test "Issue の出来事から、ラベルを付けたものだけを読む" do
      json =
        encode([
          %{
            "event" => "labeled",
            "label" => %{"name" => "factory:ready"},
            "created_at" => "2027-01-01T00:00:00Z"
          },
          %{
            "event" => "unlabeled",
            "label" => %{"name" => "factory:ready"},
            "created_at" => "2027-01-01T00:01:00Z"
          },
          %{"event" => "closed", "created_at" => "2027-01-01T00:02:00Z"}
        ])

      assert LabelEvent.parse_list(json) ==
               {:ok, [%LabelEvent{label: "factory:ready", at: ~U[2027-01-01 00:00:00Z]}]}

      assert {:error, _message} =
               LabelEvent.parse_list(encode([%{"event" => "labeled", "label" => nil}]))

      assert {:error, _message} = LabelEvent.parse_list(encode(%{}))
    end

    test "コメントの本文、書いた人の種類と関係、時刻を読む" do
      json =
        encode([
          %{
            "body" => "@braincase-factory 直して",
            "user" => %{"type" => "User"},
            "author_association" => "OWNER",
            "created_at" => "2027-01-01T02:00:00Z"
          },
          %{"body" => nil, "user" => nil, "created_at" => "2027-01-01T03:00:00Z"}
        ])

      assert Comment.parse_list(json) ==
               {:ok,
                [
                  %Comment{
                    body: "@braincase-factory 直して",
                    user_type: "User",
                    association: "OWNER",
                    at: ~U[2027-01-01 02:00:00Z]
                  },
                  %Comment{
                    body: "",
                    user_type: nil,
                    association: nil,
                    at: ~U[2027-01-01 03:00:00Z]
                  }
                ]}

      assert {:error, _message} = Comment.parse_list(encode([%{"body" => "x"}]))
      assert {:error, _message} = Comment.parse_list("{")
    end

    test "コミットの作り手のログイン名を読む。アカウントにつながらないコミットは nil にする" do
      json =
        encode([%{"author" => %{"login" => "braincase-factory[bot]"}}, %{"author" => nil}, %{}])

      assert Commit.parse_list(json) ==
               {:ok,
                [
                  %Commit{author: "braincase-factory[bot]"},
                  %Commit{author: nil},
                  %Commit{author: nil}
                ]}

      assert {:error, _message} = Commit.parse_list(encode(%{}))
    end
  end

  describe "必須のチェックとチェック" do
    test "ブランチのルールから、必須のチェックだけを読む" do
      json =
        encode([
          %{"type" => "pull_request", "parameters" => %{}},
          %{
            "type" => "required_status_checks",
            "parameters" => %{
              "required_status_checks" => [
                %{"context" => "gitleaks", "integration_id" => 15_368},
                %{"context" => "elixir / test"}
              ]
            }
          }
        ])

      assert RequiredCheck.parse_list(json) ==
               {:ok,
                [
                  %RequiredCheck{context: "gitleaks", integration_id: 15_368},
                  %RequiredCheck{context: "elixir / test", integration_id: nil}
                ]}

      assert RequiredCheck.parse_list(encode([])) == {:ok, []}
    end

    test "形の違うルールは、エラーにする" do
      bad = [
        %{
          "type" => "required_status_checks",
          "parameters" => %{"required_status_checks" => nil}
        }
      ]

      assert {:error, message} = RequiredCheck.parse_list(encode(bad))
      assert message =~ "rules[0].parameters.required_status_checks"

      bad = [
        %{
          "type" => "required_status_checks",
          "parameters" => %{"required_status_checks" => [%{}]}
        }
      ]

      assert {:error, _message} = RequiredCheck.parse_list(encode(bad))

      assert {:error, _message} =
               RequiredCheck.parse_list(encode([%{"type" => "required_status_checks"}]))

      assert {:error, _message} = RequiredCheck.parse_list(encode(%{}))
    end

    test "チェックの名前、出どころ、結果、終わった時刻を読む" do
      json =
        encode([
          %{
            "name" => "gitleaks",
            "app" => %{"id" => 15_368},
            "conclusion" => "success",
            "completed_at" => "2027-01-01T01:10:00Z"
          },
          %{"name" => "elixir / test", "app" => nil, "conclusion" => nil, "completed_at" => nil}
        ])

      assert CheckRun.parse_list(json) ==
               {:ok,
                [
                  %CheckRun{
                    name: "gitleaks",
                    app_id: 15_368,
                    conclusion: "success",
                    completed_at: ~U[2027-01-01 01:10:00Z]
                  },
                  %CheckRun{
                    name: "elixir / test",
                    app_id: nil,
                    conclusion: nil,
                    completed_at: nil
                  }
                ]}

      assert {:error, _message} = CheckRun.parse_list(encode([%{"name" => 1}]))
      assert {:error, _message} = CheckRun.parse_list(encode(%{"check_runs" => []}))
    end
  end

  describe "ジョブの情報" do
    @job_info %{
      "job_type" => "implement",
      "issue_number" => 12,
      "pr_number" => nil,
      "agent_step" => "Run the agent",
      "agent_timeout_minutes" => 45
    }

    test "実行の種類、Issue と PR の番号、エージェントの step と時間の上限を読む" do
      assert JobInfo.parse(encode(@job_info), "implement") ==
               {:ok,
                %JobInfo{
                  job_type: "implement",
                  issue_number: 12,
                  pr_number: nil,
                  agent_step: "Run the agent",
                  agent_timeout_minutes: 45
                }}

      assert {:ok, %JobInfo{issue_number: nil}} =
               JobInfo.parse(encode(Map.delete(@job_info, "issue_number")), "implement")
    end

    test "中身の実行の種類が、ファイルの名前の実行の種類と違えば、エラーにする" do
      # 修正のジョブの情報のファイルに、実装のジョブの情報を入れても、実装のジョブの情報にならない
      assert {:error, message} = JobInfo.parse(encode(@job_info), "fix")
      assert message =~ "job_info.job_type"
      assert message =~ "fix"
    end

    test "知らない種類や、形の違う値は、エラーにする" do
      assert {:error, message} =
               JobInfo.parse(encode(%{@job_info | "job_type" => "deploy"}), "deploy")

      assert message =~ "deploy"

      assert {:error, _message} =
               JobInfo.parse(encode(%{@job_info | "job_type" => 1}), "implement")

      assert {:error, _message} =
               JobInfo.parse(encode(%{@job_info | "issue_number" => "12"}), "implement")

      assert {:error, _message} =
               JobInfo.parse(encode(%{@job_info | "agent_timeout_minutes" => nil}), "implement")
    end
  end

  describe "エージェントの申告" do
    test "終わり方、ターン数、見積もりの額、モデルを読む。ないものは nil にする" do
      json =
        encode(%{
          "subtype" => "success",
          "num_turns" => 0,
          "total_cost_usd" => 1,
          "model" => "claude-opus-5-5"
        })

      assert AgentReport.parse(json, "review") ==
               {:ok,
                %AgentReport{
                  job_type: "review",
                  subtype: "success",
                  turns: 0,
                  cost_usd: 1,
                  model: "claude-opus-5-5"
                }}

      assert AgentReport.parse(encode(%{}), "fix") ==
               {:ok,
                %AgentReport{job_type: "fix", subtype: nil, turns: nil, cost_usd: nil, model: nil}}
    end

    test "実行の種類は渡されたものを使い、中身の job_type は見ない" do
      assert {:ok, %AgentReport{job_type: "implement"}} =
               AgentReport.parse(encode(%{"job_type" => "review"}), "implement")
    end

    test "形の違う値は、エラーにする" do
      assert {:error, message} = AgentReport.parse(encode(%{"num_turns" => -1}), "fix")
      assert message =~ "agent_report.num_turns"
      assert {:error, _message} = AgentReport.parse(encode(%{"total_cost_usd" => -0.1}), "fix")
      assert {:error, _message} = AgentReport.parse(encode(%{"total_cost_usd" => "1"}), "fix")
      assert {:error, _message} = AgentReport.parse(encode(%{"model" => 1}), "fix")
    end

    test "モデルの名前の形でない model は、記録に書かないよう nil にする" do
      for model <- ["claude-opus-5-5[1m]", "claude-haiku-5-5"] do
        assert {:ok, %AgentReport{model: ^model}} =
                 AgentReport.parse(encode(%{"model" => model}), "fix")
      end

      for model <- ["", "Claude Opus", "a b", "claude/opus", String.duplicate("a", 65), "-opus"] do
        assert {:ok, %AgentReport{model: nil, turns: 3}} =
                 AgentReport.parse(encode(%{"model" => model, "num_turns" => 3}), "fix")
      end
    end
  end

  test "時刻を、秒までの UTC の ISO 8601 で書く" do
    assert Input.format_time(nil) == nil
    assert Input.format_time(~U[2027-01-01 00:00:00Z]) == "2027-01-01T00:00:00Z"
  end
end
