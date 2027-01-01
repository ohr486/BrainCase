defmodule BrainCase.Factory.Record.CountTest do
  @moduledoc false
  # 工場の実行の記録から、昇格の条件と工場の指標を数えるテスト (templates/brain/README.md の「数え方」)
  use ExUnit.Case, async: true

  alias BrainCase.Factory.Record.Count
  alias BrainCase.Factory.Record.Row

  @from ~U[2027-01-01 00:00:00Z]
  @to ~U[2027-02-01 00:00:00Z]

  defp run(overrides) do
    struct!(
      %Row.AgentRun{
        issue_number: 1,
        pr_number: 10,
        run_id: 100,
        run_attempt: 1,
        job_type: "implement",
        result: "success",
        cost_usd: 0.5,
        finished_at: ~U[2027-01-02 00:00:00Z]
      },
      overrides
    )
  end

  defp pr(overrides) do
    struct!(
      %Row.PullRequest{
        issue_number: 1,
        pr_number: 10,
        merged: true,
        fix_requests: 0,
        human_pushes: 0,
        ready_at: ~U[2027-01-02 00:00:00Z],
        opened_at: ~U[2027-01-02 00:10:00Z],
        checks_passed_at: ~U[2027-01-02 00:20:00Z],
        closed_at: ~U[2027-01-02 01:00:00Z]
      },
      overrides
    )
  end

  defp count(runs, prs), do: Count.count(runs, prs, @from, @to)

  describe "人の介入" do
    test "修正の依頼も人の push もなくマージした PR の作業は、介入に数えない" do
      assert %{works: 1, intervened: 0, rate: +0.0, pending: 0} =
               count([run(%{})], [pr(%{})]).intervention
    end

    test "PR を作らずに止まった作業は介入に数え、期間は実行が終わった時刻で入れる" do
      for result <- ~w(no_pr max_turns max_budget timeout error cancelled) do
        stopped = run(%{pr_number: nil, result: result})

        assert %{works: 1, intervened: 1, rate: 1.0} = count([stopped], []).intervention,
               "#{result} を介入に数えなかった"
      end

      outside = run(%{pr_number: nil, result: "no_pr", finished_at: ~U[2026-12-31 23:59:59Z]})
      assert %{works: 0, rate: nil} = count([outside], []).intervention
    end

    test "修正を頼んだ PR、人が push した PR、マージせずに閉じた PR の作業は、介入に数える" do
      for changed <- [%{fix_requests: 1}, %{human_pushes: 2}, %{merged: false}] do
        assert %{works: 1, intervened: 1} = count([run(%{})], [pr(changed)]).intervention,
               "#{inspect(changed)} を介入に数えなかった"
      end
    end

    test "閉じて開き直した PR は、閉じた時刻が最も新しい行で数える" do
      first = pr(%{merged: false, closed_at: ~U[2027-01-02 01:00:00Z]})
      last = pr(%{merged: true, closed_at: ~U[2027-01-03 01:00:00Z]})

      assert %{works: 1, intervened: 0} = count([run(%{})], [last, first]).intervention
      assert %{works: 1, intervened: 0} = count([run(%{})], [first, last]).intervention
    end

    test "PR を作った作業は、PR を閉じた時刻で期間に入れる" do
      closed_next_month = pr(%{closed_at: ~U[2027-02-01 00:00:00Z]})

      assert %{works: 0} = count([run(%{})], [closed_next_month]).intervention

      assert %{works: 1} =
               Count.count([run(%{})], [closed_next_month], @to, ~U[2027-03-01 00:00:00Z]).intervention
    end

    test "PR がまだ閉じていない作業は、結果待ちに数え、作業には数えない" do
      assert %{works: 0, pending: 1, rate: nil} = count([run(%{})], []).intervention
    end

    test "期間の終わりより後に終わった実行は、結果待ちにも数えない" do
      later = run(%{finished_at: ~U[2027-02-01 00:00:00Z]})
      assert %{pending: 0} = count([later], []).intervention
    end

    test "修正とレビューの実行は、作業に数えない" do
      others = [run(%{job_type: "fix", run_id: 101}), run(%{job_type: "review", run_id: 102})]
      assert %{works: 0, pending: 0} = count(others, [pr(%{})]).intervention
    end
  end

  describe "自動で更新された回数と、修正なしでマージされた割合" do
    test "期間に閉じた PR のうち、マージして介入のないものを数える" do
      prs = [
        pr(%{pr_number: 10}),
        pr(%{pr_number: 11, fix_requests: 1}),
        pr(%{pr_number: 12, merged: false}),
        pr(%{pr_number: 13, closed_at: ~U[2027-02-01 00:00:00Z]})
      ]

      result = count([], prs)
      assert result.auto_updates == 1
      assert result.merged == 2
      assert result.merged_without_fix_rate == 0.5
    end

    test "閉じて開き直した PR は、閉じた時刻が最も新しい行で数える" do
      prs = [pr(%{merged: false}), pr(%{merged: true, closed_at: ~U[2027-01-03 00:00:00Z]})]

      assert %{auto_updates: 1, merged: 1} = count([], prs)
    end
  end

  describe "本番へのリリースと事故" do
    test "記録に本番の種類がないので、0 と数える" do
      assert %{releases: 0, incidents: 0} = count([run(%{})], [pr(%{})])
    end
  end

  describe "リードタイム" do
    test "マージした PR で、PR ができるまで、必須のチェックが通るまで、マージするまでを秒で数える" do
      prs = [
        pr(%{pr_number: 10}),
        pr(%{
          pr_number: 11,
          opened_at: ~U[2027-01-02 00:30:00Z],
          checks_passed_at: ~U[2027-01-02 01:30:00Z],
          closed_at: ~U[2027-01-02 03:30:00Z]
        }),
        pr(%{pr_number: 12, merged: false})
      ]

      assert count([], prs).lead_time == %{
               until_pr: %{count: 2, median_seconds: 1200.0, max_seconds: 1800},
               until_checks: %{count: 2, median_seconds: 2100.0, max_seconds: 3600},
               until_merge: %{count: 2, median_seconds: 4800.0, max_seconds: 7200}
             }
    end

    test "時刻がない区間は数えない" do
      prs = [pr(%{ready_at: nil, checks_passed_at: nil})]

      assert count([], prs).lead_time == %{
               until_pr: %{count: 0, median_seconds: nil, max_seconds: nil},
               until_checks: %{count: 0, median_seconds: nil, max_seconds: nil},
               until_merge: %{count: 0, median_seconds: nil, max_seconds: nil}
             }
    end

    test "数が奇数なら、真ん中の値を中央値にする" do
      prs =
        for {number, minutes} <- [{10, 10}, {11, 30}, {12, 20}] do
          pr(%{
            pr_number: number,
            opened_at: DateTime.add(~U[2027-01-02 00:00:00Z], minutes * 60)
          })
        end

      assert %{count: 3, median_seconds: 1200.0, max_seconds: 1800} =
               count([], prs).lead_time.until_pr
    end
  end

  describe "コスト" do
    test "期間に終わった実行の見積もりの額を足し、額の分からない実行の数も出す" do
      runs = [
        run(%{run_id: 1, cost_usd: 0.5}),
        run(%{run_id: 2, job_type: "review", cost_usd: 0.25}),
        run(%{run_id: 3, cost_usd: nil}),
        run(%{run_id: 4, cost_usd: 9.0, finished_at: ~U[2027-02-01 00:00:00Z]})
      ]

      assert count(runs, []).cost == %{total_usd: 0.75, runs: 3, unknown: 1}
    end

    test "実行がなければ 0 にする" do
      assert count([], []).cost == %{total_usd: 0, runs: 0, unknown: 0}
    end
  end
end
