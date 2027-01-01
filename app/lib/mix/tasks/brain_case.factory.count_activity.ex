defmodule Mix.Tasks.BrainCase.Factory.CountActivity do
  @shortdoc "利用状況の記録から、期間を決めて、起票、実装、レビュー、工場の作業への人の手入れを数える"

  @moduledoc """
  利用状況の記録 (記録だけのブランチの `brain/data/activity/events/`) を読み、期間を決めて数える
  (BrainCase.Factory.Activity.Count)。数え方の正本は templates/brain/README.md の「利用状況」の「数え方」の表である。

      mix brain_case.factory.count_activity --data-dir brain/data --from 2027-01-01T00:00:00Z \\
        --to 2027-02-01T00:00:00Z --output result.json

  - `--data-dir`: 記録のディレクトリ (記録だけのブランチを取り出した場所の `brain/data`)。
    `activity/events/` の月ごとのファイル (`*.jsonl`) をすべて読む (工場が実装を始めてよい印の、Issue ごとの
    最初の1回を、期間の外も含めて決めるため)。ディレクトリがなければ、記録がないものとして数える
  - `--from`、`--to`: 期間。UTC の ISO 8601 (`2027-01-01T00:00:00Z`)。始まりを含み、終わりを含まない

  結果を `--output` の JSON に書く。`[...]` は、分け方の項目と数 (`count`) を持つマップの一覧である。

      {
        "status": "ok",
        "period": {"from": ..., "to": ...},
        "issues_opened": {"total": 起票の数, "by": [{"actor_role", "worker", "count"}, ...]},
        "pull_requests": {"opened": 作った PR の数, "merged": マージした PR の数,
                          "opened_by": [{"worker", "count"}, ...], "merged_by": [{"worker", "count"}, ...]},
        "reviews": {"submitted": レビューの数, "factory": 工場の AI のレビューの数,
                    "submitted_by": [{"actor_role", "review_state", "count"}, ...],
                    "factory_by": [{"actor_role", "count"}, ...]},
        "factory_interventions": {"total": 工場の作業への人の手入れの数, "by": [{"event", "count"}, ...]},
        "ignored": [{"file": 記録のディレクトリからのパス, "line": 行の番号, "reason": 理由}, ...]
      }

  壊れた行と、記録の形の表にない値の行 (記録の形の版が知らない値を含む) は、数えずに `ignored` に出す (黙って捨てない)。
  そのときは、Mix のシェルにもその数を出す。引数が足りないか、期間の形が違うか、始まりが終わりより前でないときは、
  失敗で終わる。
  """

  use Mix.Task

  alias BrainCase.Factory.Activity.Count
  alias BrainCase.Factory.MixTask

  @switches [data_dir: :string, from: :string, to: :string, output: :string]
  @required [:data_dir, :from, :to, :output]
  @usage "mix brain_case.factory.count_activity --data-dir <記録のディレクトリ> --from <始まり> --to <終わり> " <>
           "--output <結果の JSON>"

  @impl Mix.Task
  def run(args) do
    opts = MixTask.parse_args!(args, @switches, @usage, @required)
    {from, to} = MixTask.period!(opts[:from], opts[:to])
    {rows, ignored} = MixTask.read_rows!(opts[:data_dir], :activity_events)

    result =
      rows
      |> Count.count(from, to)
      |> Map.merge(%{
        "status" => "ok",
        "period" => %{"from" => opts[:from], "to" => opts[:to]},
        "ignored" => ignored
      })

    MixTask.write_result!(opts[:output], result, "count activity")

    if ignored != [],
      do: Mix.shell().info("数えなかった行が #{length(ignored)} つある (結果の ignored を見る)")
  end
end
