defmodule BrainCase.Factory.Test.Generators do
  @moduledoc """
  性質のテスト (プロパティベーステスト。StreamData) で使う、値を作る部品 (ジェネレーター)。

  調べた結果と決めたこと (#101) は brain/adr/research/2027-01-02-property-based-testing.md にある。

  - 乱数の種は ExUnit の種を使う (StreamData の既定)。CI で落ちたら、ログの `Running ExUnit with seed: <種>` の種で、
    手元で `make test ARGS="--seed <種>"` として再現する
  - 回数は既定の 100 回のままにし、どの性質にも時間の上限 (`max_run_time/0`) を付ける。回数を増やしたときに、
    値を作る時間が延びて ExUnit の 60 秒の上限に当たらないための備えである
  """

  import ExUnitProperties, only: [gen: 2]
  import StreamData

  alias BrainCase.Factory.Record

  # 利用状況の表 (templates/brain/README.md の「利用状況」) にある値
  @events ~w(issue_opened issue_closed issue_reopened pr_opened pr_merged pr_closed pr_reopened review_submitted
             review_comment_created factory_review_created comment_created label_added label_removed)
  @label_events ~w(label_added label_removed)
  @labels [
    "type:task",
    "worker:factory",
    "worker:local-agent",
    "factory:ready",
    "needs:template",
    "other"
  ]
  @review_states ~w(approved changes_requested commented dismissed)

  # 作る時刻の範囲。月をまたぎ、数えるテストの期間 (2027-01) の前と後も含める
  @time_origin ~U[2026-12-15 00:00:00Z]
  @time_span_seconds 86_400 * 62

  # 性質1つにかける時間の上限 (ミリ秒)。ExUnit の 60 秒より十分に短くする
  @max_run_time 10_000

  @doc "性質1つにかける時間の上限 (ミリ秒)。`check all` の `:max_run_time` に渡す"
  @spec max_run_time() :: pos_integer()
  def max_run_time, do: @max_run_time

  @doc """
  利用状況の記録の1行 (記録のファイルに書く前のマップ)。記録の形の表のとおりに読める行だけを作る
  (ラベルの出来事には `label` を、レビューには `review_state` を必ず入れる)。
  `event_id` は出来事と数の組で、同じ値が出ることがある (一意にするのは使う側)
  """
  @spec activity_record() :: StreamData.t(Record.t())
  def activity_record do
    gen all event <- member_of(@events),
            kind <- member_of(~w(issue pull_request)),
            number <- integer(1..5),
            actor_role <- nullable(member_of(~w(human factory workflow bot))),
            work_issue <- nullable(integer(1..5)),
            worker <- nullable(member_of(~w(factory local-agent human))),
            label <- label(event),
            review_state <- review_state(event),
            occurred_at <- time(),
            id <- integer(1..1_000_000) do
      %{
        "schema" => Record.schema(),
        "event_id" => "#{event}:#{id}",
        "event" => event,
        "kind" => kind,
        "number" => number,
        "actor_role" => actor_role,
        "work_issue" => work_issue,
        "worker" => worker,
        "label" => label,
        "review_state" => review_state,
        "occurred_at" => occurred_at
      }
    end
  end

  @doc """
  Issue や PR の本文の1行。チェックボックス (埋めたもの、埋めていないもの、「→」の根拠や「→ 該当なし」を続けたもの)、
  `要確認:` の行、コードブロックの区切り、見出し、引用、ほかの文を混ぜて作る。項目の文は少ない種類にして、
  Issue と PR で同じ文の項目が出るようにする
  """
  @spec body_line() :: StreamData.t(String.t())
  def body_line do
    item = member_of(~w(A B C))

    one_of([
      map(item, &"- [ ] #{&1}"),
      map(item, &"- [x] #{&1}"),
      map(item, &"- [x] #{&1} → 該当なし"),
      map(item, &"- [x] #{&1} → 満たした"),
      map(item, &"> - [x] #{&1}"),
      constant("  - 要確認: テストを1つ消した"),
      constant("```"),
      constant("## 見出し"),
      string(:printable, max_length: 10)
    ])
  end

  defp label(event) when event in @label_events, do: member_of(@labels)
  defp label(_event), do: nullable(member_of(@labels))

  defp review_state("review_submitted"), do: member_of(@review_states)
  defp review_state(_event), do: constant(nil)

  defp time do
    map(
      integer(0..@time_span_seconds),
      &(@time_origin |> DateTime.add(&1) |> DateTime.to_iso8601())
    )
  end
end
