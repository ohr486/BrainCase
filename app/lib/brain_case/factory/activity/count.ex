defmodule BrainCase.Factory.Activity.Count do
  @moduledoc """
  利用状況の記録 (`activity_events`) から、期間を決めて、起票、実装、レビュー、工場の作業への人の手入れを数える。
  何をどう数えるかは、templates/brain/README.md の「利用状況」の「数え方」の表のとおりにする (正本は表)。
  ここには、表に書いていない決めごとだけを書く。

  - 期間は `occurred_at` で決め、始まり (`from`) を含み、終わり (`to`) を含まない
  - 分けて数えた結果は、分け方の項目と数 (`count`) を持つマップの一覧にする。`null` の値 (役目や作業者が分からない
    もの) も1つの分け方として出す (数から黙って外さない)。並びは分け方の値の順 (`null` が先)
  - レビュー (`review_submitted`) は、役目ごとに加えて、レビューの種類 (`review_state`) ごとにも分ける。
    行へのコメントを1つ付けただけでも、GitHub は種類が `commented` のレビューを作るので、その分を見分けるため
  - 工場の作業への人の手入れの、工場が実装を始めてよい印の「Issue ごとの最初の1回」は、期間の外も含めて、
    渡した記録のすべての行から決める (行は `occurred_at` と `event_id` の順に見る)。印は Issue に付けるものなので、
    最初の1回は Issue (`kind` が `issue`) の行だけから決め、PR に付けた印は、最初でも手入れに数える

  判断は純粋な関数に置き、ファイルは読まない (ソフトウェアアーキテクチャの ADR の決まり2)。
  記録のファイルを読むのは、Mix のタスク (`mix brain_case.factory.count_activity`) である。

  公開の API (同じ ADR の決まり3): 利用状況の Mix のタスク (`mix brain_case.factory.count_activity`) から呼ぶ。
  """

  alias BrainCase.Factory.Record
  alias BrainCase.Factory.Record.Row.ActivityEvent

  # 人がすることに決まっている操作のうち、出来事の種類だけで決まるもの (数え方の表の「工場の作業への人の手入れ」)。
  # 行へのコメントは、レビューの中のものなので数えない (review_submitted で数える)
  @expected_events ~w(issue_opened pr_merged review_comment_created)
  # 人が付けることに決まっているラベルの接頭辞
  @expected_label_prefixes ~w(type: worker:)

  @typedoc "分けて数えた1つ。鍵は分け方の項目の名前と \"count\""
  @type tally :: %{required(String.t()) => String.t() | non_neg_integer() | nil}

  @typedoc "数えた結果"
  @type t :: %{
          required(String.t()) => %{required(String.t()) => non_neg_integer() | [tally()]}
        }

  @doc """
  記録の行 (期間の外も含めて、すべて) を受け取り、期間の中を数える。結果の形は
  `mix brain_case.factory.count_activity` の説明にある。
  """
  @spec count([ActivityEvent.t()], DateTime.t(), DateTime.t()) :: t()
  def count(rows, from, to) do
    in_period = Enum.filter(rows, &in_period?(&1, from, to))
    issues_opened = events(in_period, "issue_opened")
    pr_opened = events(in_period, "pr_opened")
    pr_merged = events(in_period, "pr_merged")
    reviews = events(in_period, "review_submitted")
    factory_reviews = events(in_period, "factory_review_created")
    interventions = interventions(rows, in_period)

    %{
      "issues_opened" => %{
        "total" => length(issues_opened),
        "by" => tally(issues_opened, [:actor_role, :worker])
      },
      "pull_requests" => %{
        "opened" => length(pr_opened),
        "merged" => length(pr_merged),
        "opened_by" => tally(pr_opened, [:worker]),
        "merged_by" => tally(pr_merged, [:worker])
      },
      "reviews" => %{
        "submitted" => length(reviews),
        "factory" => length(factory_reviews),
        "submitted_by" => tally(reviews, [:actor_role, :review_state]),
        "factory_by" => tally(factory_reviews, [:actor_role])
      },
      "factory_interventions" => %{
        "total" => length(interventions),
        "by" => tally(interventions, [:event])
      }
    }
  end

  defp in_period?(%ActivityEvent{occurred_at: at}, from, to),
    do: DateTime.compare(at, from) != :lt and DateTime.compare(at, to) == :lt

  defp events(rows, event), do: Enum.filter(rows, &(&1.event == event))

  defp tally(rows, keys) do
    rows
    |> Enum.frequencies_by(fn row -> Enum.map(keys, &Map.fetch!(row, &1)) end)
    |> Enum.sort()
    |> Enum.map(fn {values, count} ->
      keys
      |> Enum.zip(values)
      |> Map.new(fn {key, value} -> {Atom.to_string(key), value} end)
      |> Map.put("count", count)
    end)
  end

  # 工場の作業 (worker が factory) で、人 (actor_role が human) が動かした出来事のうち、人がすることに決まっている
  # 操作を除いたもの
  defp interventions(rows, in_period) do
    first_ready = first_ready_labels(rows)

    Enum.filter(in_period, fn row ->
      row.worker == "factory" and row.actor_role == "human" and not expected?(row, first_ready)
    end)
  end

  # 工場が実装を始めてよい印を Issue に付けた出来事のうち、Issue ごとの最初の1回の event_id
  defp first_ready_labels(rows) do
    rows
    |> Enum.filter(
      &(&1.event == "label_added" and &1.kind == "issue" and &1.label == Record.ready_label())
    )
    |> Enum.sort_by(&{DateTime.to_unix(&1.occurred_at), &1.event_id})
    |> Enum.uniq_by(& &1.number)
    |> MapSet.new(& &1.event_id)
  end

  defp expected?(%ActivityEvent{event: event}, _first_ready) when event in @expected_events,
    do: true

  defp expected?(
         %ActivityEvent{event: "review_submitted", review_state: "approved"},
         _first_ready
       ),
       do: true

  defp expected?(%ActivityEvent{event: "label_added", label: label, event_id: id}, first_ready),
    do: MapSet.member?(first_ready, id) or expected_label?(label)

  defp expected?(%ActivityEvent{}, _first_ready), do: false

  # label_added の label は、読むときに必ずあると確かめてある (`BrainCase.Factory.Record.Row`)
  defp expected_label?(label), do: String.starts_with?(label, @expected_label_prefixes)
end
