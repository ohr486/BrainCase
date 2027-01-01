defmodule BrainCase.Factory.RecordParseTest do
  @moduledoc false
  # 記録の入力 (GitHub の REST API の JSON と、工場のワークフローが書く JSON) を、境界で構造体にするテスト
  use ExUnit.Case, async: true

  alias BrainCase.Factory.PrRecord.Activity
  alias BrainCase.Factory.PrRecord.Checks
  alias BrainCase.Factory.PrRecord.PullRequest
  alias BrainCase.Factory.RecordInput
  alias BrainCase.Factory.RunRecord.Agent
  alias BrainCase.Factory.RunRecord.Job
  alias BrainCase.Factory.RunRecord.Meta
  alias BrainCase.Factory.RunRecord.Pull
  alias BrainCase.Factory.RunRecord.Run

  defp encode(value), do: JSON.encode!(value)

  describe "ワークフローの実行" do
    test "実行の ID と試行の番号と、試行が始まった時刻を読む" do
      json =
        encode(%{
          "id" => 100,
          "run_attempt" => 2,
          "run_started_at" => "2027-01-01T00:00:00Z",
          "name" => "Factory"
        })

      assert Run.parse(json) ==
               {:ok, %Run{id: 100, attempt: 2, started_at: ~U[2027-01-01 00:00:00Z]}}
    end

    test "JSON でない、オブジェクトでない、ID がないときは、エラーにする" do
      assert {:error, message} = Run.parse("not json")
      assert message =~ "run"
      assert {:error, _message} = Run.parse("[]")
      assert {:error, message} = Run.parse(encode(%{"run_attempt" => 1}))
      assert message =~ "run.id"
      assert {:error, _message} = Run.parse(encode(%{"id" => 0, "run_attempt" => 1}))
      assert {:error, message} = Run.parse(encode(%{"id" => 1, "run_attempt" => 1}))
      assert message =~ "run.run_started_at"
    end
  end

  describe "ジョブの一覧" do
    test "ジョブと step の結果と時刻を読み、ジョブの種類を名前の最後の区切りから読む" do
      json =
        encode(%{
          "total_count" => 1,
          "jobs" => [
            %{
              "name" => "review / review",
              "conclusion" => "success",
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
      assert review.job_type == "review"
      assert review.completed_at == ~U[2027-01-01 00:25:00Z]

      assert review.steps == [
               %{
                 name: "Review the pull request",
                 conclusion: "success",
                 started_at: ~U[2026-12-31 15:00:00Z],
                 completed_at: ~U[2027-01-01 00:20:00Z]
               }
             ]

      assert %Job{job_type: "implement", conclusion: nil, completed_at: nil, steps: []} =
               implement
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
    end
  end

  describe "ジョブの情報" do
    @meta %{
      "job_type" => "implement",
      "issue_number" => 12,
      "pr_number" => nil,
      "agent_step" => "Run the agent",
      "agent_timeout_minutes" => 45
    }

    test "実行の種類、Issue と PR の番号、エージェントの step と時間の上限を読む" do
      assert Meta.parse(encode(@meta)) ==
               {:ok,
                %Meta{
                  job_type: "implement",
                  issue_number: 12,
                  pr_number: nil,
                  agent_step: "Run the agent",
                  agent_timeout_minutes: 45
                }}

      assert {:ok, %Meta{issue_number: nil}} =
               Meta.parse(encode(Map.delete(@meta, "issue_number")))
    end

    test "知らない種類や、形の違う値は、エラーにする" do
      assert {:error, message} = Meta.parse(encode(%{@meta | "job_type" => "deploy"}))
      assert message =~ "meta.job_type"
      assert {:error, _message} = Meta.parse(encode(%{@meta | "job_type" => 1}))
      assert {:error, _message} = Meta.parse(encode(%{@meta | "issue_number" => "12"}))
      assert {:error, _message} = Meta.parse(encode(%{@meta | "agent_timeout_minutes" => nil}))
    end
  end

  describe "エージェントの申告の値" do
    test "終わり方、ターン数、見積もりの額、モデルを読む。ないものは nil にする" do
      json =
        encode(%{
          "subtype" => "success",
          "num_turns" => 0,
          "total_cost_usd" => 1,
          "model" => "claude-opus-5-5"
        })

      assert Agent.parse(json, "review") ==
               {:ok,
                %Agent{
                  job_type: "review",
                  subtype: "success",
                  turns: 0,
                  cost_usd: 1,
                  model: "claude-opus-5-5"
                }}

      assert Agent.parse(encode(%{}), "fix") ==
               {:ok, %Agent{job_type: "fix", subtype: nil, turns: nil, cost_usd: nil, model: nil}}
    end

    test "実行の種類は渡されたものを使い、中身の job_type は見ない" do
      assert {:ok, %Agent{job_type: "implement"}} =
               Agent.parse(encode(%{"job_type" => "review"}), "implement")
    end

    test "形の違う値は、エラーにする" do
      assert {:error, _message} = Agent.parse(encode(%{"num_turns" => -1}), "fix")

      assert {:error, _message} =
               Agent.parse(encode(%{"total_cost_usd" => -0.1}), "fix")

      assert {:error, _message} =
               Agent.parse(encode(%{"total_cost_usd" => "1"}), "fix")

      assert {:error, _message} = Agent.parse(encode(%{"model" => 1}), "fix")
    end

    test "モデルの名前の形でない model は、記録に書かないよう nil にする" do
      for model <- ["claude-opus-5-5[1m]", "claude-haiku-5-5"] do
        assert {:ok, %Agent{model: ^model}} =
                 Agent.parse(encode(%{"model" => model}), "fix")
      end

      for model <- ["", "Claude Opus", "a b", "claude/opus", String.duplicate("a", 65), "-opus"] do
        assert {:ok, %Agent{model: nil, turns: 3}} =
                 Agent.parse(encode(%{"model" => model, "num_turns" => 3}), "fix")
      end
    end
  end

  describe "PR の一覧" do
    test "PR の番号、作り手、ブランチ、作った時刻を読む" do
      json =
        encode([
          %{
            "number" => 34,
            "user" => %{"login" => "braincase-factory[bot]"},
            "head" => %{"ref" => "claude/issue-12-x"},
            "created_at" => "2027-01-01T00:15:00Z"
          },
          %{
            "number" => 35,
            "user" => nil,
            "head" => %{"ref" => "b"},
            "created_at" => "2027-01-01T00:16:00Z"
          }
        ])

      assert {:ok, [first, second]} = Pull.parse_list(json)

      assert first == %Pull{
               number: 34,
               author: "braincase-factory[bot]",
               head_ref: "claude/issue-12-x",
               created_at: ~U[2027-01-01 00:15:00Z]
             }

      assert second.author == nil
    end

    test "配列でないか、形の違う PR は、エラーにする" do
      assert {:error, message} = Pull.parse_list(encode(%{}))
      assert message =~ "pulls"
      assert {:error, message} = Pull.parse_list(encode([%{"number" => 1, "head" => "x"}]))
      assert message =~ "pulls[0].head"
    end
  end

  describe "閉じた PR" do
    @pull %{
      "number" => 34,
      "user" => %{"login" => "braincase-factory[bot]"},
      "head" => %{"ref" => "claude/issue-12-x"},
      "merged" => true,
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

      open = @pull |> Map.merge(%{"closed_at" => nil, "user" => %{}}) |> Map.delete("merged")

      assert {:ok, %PullRequest{closed_at: nil, author: nil, merged: false}} =
               PullRequest.parse(encode(open))
    end

    test "形の違う値は、エラーにする" do
      assert {:error, _message} = PullRequest.parse(encode(%{@pull | "merged" => "yes"}))
      assert {:error, _message} = PullRequest.parse(encode(Map.delete(@pull, "created_at")))
      assert {:error, _message} = PullRequest.parse(encode(%{@pull | "head" => %{"ref" => nil}}))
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

      assert Activity.label_events(json) ==
               {:ok, [%{label: "factory:ready", at: ~U[2027-01-01 00:00:00Z]}]}

      assert {:error, _message} =
               Activity.label_events(encode([%{"event" => "labeled", "label" => nil}]))

      assert {:error, _message} = Activity.label_events(encode(%{}))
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

      assert Activity.comments(json) ==
               {:ok,
                [
                  %{
                    body: "@braincase-factory 直して",
                    user_type: "User",
                    association: "OWNER",
                    at: ~U[2027-01-01 02:00:00Z]
                  },
                  %{body: "", user_type: nil, association: nil, at: ~U[2027-01-01 03:00:00Z]}
                ]}

      assert {:error, _message} = Activity.comments(encode([%{"body" => "x"}]))
      assert {:error, _message} = Activity.comments("{")
    end

    test "コミットの作り手のログイン名を読む。アカウントにつながらないコミットは nil にする" do
      json =
        encode([%{"author" => %{"login" => "braincase-factory[bot]"}}, %{"author" => nil}, %{}])

      assert Activity.commit_authors(json) == {:ok, ["braincase-factory[bot]", nil, nil]}
      assert {:error, _message} = Activity.commit_authors(encode(%{}))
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

      assert Checks.required(json) ==
               {:ok,
                [
                  %{context: "gitleaks", integration_id: 15_368},
                  %{context: "elixir / test", integration_id: nil}
                ]}

      assert Checks.required(encode([])) == {:ok, []}
    end

    test "形の違うルールは、エラーにする" do
      bad = [
        %{"type" => "required_status_checks", "parameters" => %{"required_status_checks" => nil}}
      ]

      assert {:error, message} = Checks.required(encode(bad))
      assert message =~ "rules[0].parameters.required_status_checks"

      bad = [
        %{
          "type" => "required_status_checks",
          "parameters" => %{"required_status_checks" => [%{}]}
        }
      ]

      assert {:error, _message} = Checks.required(encode(bad))
      assert {:error, _message} = Checks.required(encode([%{"type" => "required_status_checks"}]))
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

      assert Checks.check_runs(json) ==
               {:ok,
                [
                  %{
                    name: "gitleaks",
                    app_id: 15_368,
                    conclusion: "success",
                    completed_at: ~U[2027-01-01 01:10:00Z]
                  },
                  %{name: "elixir / test", app_id: nil, conclusion: nil, completed_at: nil}
                ]}

      assert {:error, _message} = Checks.check_runs(encode([%{"name" => 1}]))
      assert {:error, _message} = Checks.check_runs(encode(%{"check_runs" => []}))
    end
  end

  test "時刻を、秒までの UTC の ISO 8601 で書く" do
    assert RecordInput.format_time(nil) == nil
    assert RecordInput.format_time(~U[2027-01-01 00:00:00Z]) == "2027-01-01T00:00:00Z"
  end
end
