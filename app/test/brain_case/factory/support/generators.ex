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
  @actor_roles ~w(human factory workflow bot)
  @workers ~w(factory local-agent human)

  # 作る時刻の範囲。月をまたぎ、数えるテストの期間 (2027-01) の前と後も含める
  @time_origin ~U[2026-12-15 00:00:00Z]
  @time_span_seconds 86_400 * 62

  # 数え方の性質で重ねる時刻。同じ秒を出し、期間 (2027-01) の前の時刻も入れる (最初の印は期間の外の行も含めて決める)
  @crowded_times ["2026-12-31T23:59:59Z", "2027-01-10T00:00:00Z", "2027-01-10T00:00:01Z"]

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
    record(%{
      events: member_of(@events),
      kinds: member_of(~w(issue pull_request)),
      numbers: integer(1..5),
      actor_roles: nullable(member_of(@actor_roles)),
      workers: nullable(member_of(@workers)),
      label_of: &label/1,
      times: time()
    })
  end

  @doc """
  数え方の性質のための、利用状況の記録の1行。`activity_record/0` と同じく読める行だけを作るが、
  Issue に工場が実装を始めてよい印 (`factory:ready`) を付けた行と、同じ Issue の番号と、同じ時刻と、
  人が工場の作業にした操作 (役目が `human`、作業者が `factory`) が重なりやすくする。
  Issue ごとの最初の印の決め方 (`BrainCase.Factory.Activity.Count`) は、同じ Issue の印に、期間の中で人が工場の作業に
  したものと、そうでないもの (期間の外か、人が工場の作業にしたものでない) が両方あるときにしか、数に効かない。
  そのうち `event_id` の順は、同じ時刻のときにしか効かないため
  """
  @spec crowded_activity_record() :: StreamData.t(Record.t())
  def crowded_activity_record do
    record(%{
      events: frequency([{3, constant("label_added")}, {1, member_of(@events)}]),
      kinds: frequency([{3, constant("issue")}, {1, constant("pull_request")}]),
      numbers: integer(1..2),
      actor_roles: frequency([{3, constant("human")}, {1, nullable(member_of(@actor_roles))}]),
      workers: frequency([{3, constant("factory")}, {1, nullable(member_of(@workers))}]),
      label_of: &crowded_label/1,
      times: member_of(@crowded_times)
    })
  end

  @doc """
  利用状況の記録の、JSON のオブジェクトだが壊れているかもしれない1行。読める行から、項目を1つ消すか、
  項目の値を別の JSON の値 (型の違う値や、表にない文字列) に替えて作る。替えた後も読める行になることがある
  """
  @spec broken_activity_line() :: StreamData.t(String.t())
  def broken_activity_line do
    gen all record <- activity_record(),
            field <- member_of(Record.fields(:activity_events)),
            breakage <- one_of([constant(:delete), map(json_value(), &{:replace, &1})]) do
      record |> break(field, breakage) |> JSON.encode!()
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

  defp crowded_label(event) when event in @label_events,
    do: frequency([{3, constant("factory:ready")}, {1, member_of(@labels)}])

  defp crowded_label(event), do: label(event)

  defp record(shape) do
    gen all event <- shape.events,
            kind <- shape.kinds,
            number <- shape.numbers,
            actor_role <- shape.actor_roles,
            work_issue <- nullable(shape.numbers),
            worker <- shape.workers,
            label <- shape.label_of.(event),
            review_state <- review_state(event),
            occurred_at <- shape.times,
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

  defp break(record, field, :delete), do: Map.delete(record, field)
  defp break(record, field, {:replace, value}), do: Map.put(record, field, value)

  defp json_value do
    one_of([
      integer(),
      boolean(),
      constant(nil),
      constant("unknown"),
      string(:printable, max_length: 5),
      list_of(integer(), max_length: 2),
      constant(%{"a" => 1})
    ])
  end

  defp review_state("review_submitted"), do: member_of(@review_states)
  defp review_state(_event), do: constant(nil)

  defp time do
    map(
      integer(0..@time_span_seconds),
      &(@time_origin |> DateTime.add(&1) |> DateTime.to_iso8601())
    )
  end
end
