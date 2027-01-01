defmodule Mix.Tasks.BrainCase.Factory.CountRecords do
  @shortdoc "工場の実行の記録から、期間を決めて、昇格の条件と工場の指標を数える"

  @moduledoc """
  工場の実行の記録 (記録だけのブランチの `brain/data/factory/`) を読み、期間を決めて、自律度の昇格の条件と工場の指標を
  数える (BrainCase.Factory.Record.Count)。数え方の正本は templates/brain/README.md の「数え方」の表である。

      mix brain_case.factory.count_records --data-dir brain/data --from 2027-01-01T00:00:00Z \\
        --to 2027-02-01T00:00:00Z --output result.json

  - `--data-dir`: 記録のディレクトリ (記録だけのブランチを取り出した場所の `brain/data`)。
    `factory/agent_runs/` と `factory/pull_requests/` の月ごとのファイル (`*.jsonl`) をすべて読む。
    PR は実装の実行の後の月に閉じることがあるので、期間の月のファイルだけを読むことはしない。ディレクトリがなければ、
    記録がないものとして数える
  - `--from`、`--to`: 期間。UTC の ISO 8601 (`2027-01-01T00:00:00Z`)。始まりを含み、終わりを含まない。
    月の合計は、その月の1日から次の月の1日までにする

  結果を `--output` の JSON に書く。

      {
        "status": "ok",
        "period": {"from": ..., "to": ...},
        "releases": 0, "incidents": 0,
        "intervention": {"works": 作業の数, "intervened": 人が手を入れた数, "rate": 割合か null,
                         "pending": 結果待ちの数},
        "auto_updates": 自動で更新された回数,
        "merged": マージした PR の数, "merged_without_fix_rate": 割合か null,
        "lead_time": {"until_pr" | "until_checks" | "until_merge":
                        {"count": 数, "median_seconds": 中央値か null, "max_seconds": 最大か null}},
        "cost": {"total_usd": 見積もりの額の合計, "runs": 実行の数, "unknown": 額の分からない実行の数},
        "ignored": [{"file": 記録のディレクトリからのパス, "line": 行の番号, "reason": 理由}, ...]
      }

  壊れた行と、記録の形の版が知らない値の行は、数えずに `ignored` に出す (黙って捨てない)。そのときは、Mix のシェルにも
  その数を出す。引数が足りないか、期間の形が違うか、始まりが終わりより後のときは、失敗で終わる。
  """

  use Mix.Task

  alias BrainCase.Factory.MixTask
  alias BrainCase.Factory.Record.Count
  alias BrainCase.Factory.Record.Row

  @switches [data_dir: :string, from: :string, to: :string, output: :string]
  @required [:data_dir, :from, :to, :output]
  @usage "mix brain_case.factory.count_records --data-dir <記録のディレクトリ> --from <始まり> --to <終わり> " <>
           "--output <結果の JSON>"

  # 期間の時刻の形 (記録の時刻と同じ UTC の形。`BrainCase.Factory.Record` の記録の時刻の形とそろえる)
  @time ~r/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}Z$/

  @impl Mix.Task
  def run(args) do
    opts = MixTask.parse_args!(args, @switches, @usage, @required)
    from = time!(opts[:from], "--from")
    to = time!(opts[:to], "--to")

    if DateTime.compare(from, to) != :lt,
      do: Mix.raise("期間の始まり (--from) が、終わり (--to) より前ではない")

    {runs, run_ignored} = read_rows!(opts[:data_dir], :agent_runs)
    {pull_requests, pr_ignored} = read_rows!(opts[:data_dir], :pull_requests)
    ignored = run_ignored ++ pr_ignored

    result =
      runs
      |> Count.count(pull_requests, from, to)
      |> stringify_keys()
      |> Map.merge(%{
        "status" => "ok",
        "period" => %{"from" => opts[:from], "to" => opts[:to]},
        "ignored" => ignored
      })

    MixTask.write_result!(opts[:output], result, "count records")

    if ignored != [],
      do: Mix.shell().info("数えなかった行が #{length(ignored)} つある (結果の ignored を見る)")
  end

  defp time!(value, flag) do
    with true <- Regex.match?(@time, value),
         {:ok, time, 0} <- DateTime.from_iso8601(value) do
      time
    else
      _other ->
        Mix.raise("#{flag} が UTC の ISO 8601 の時刻 (2027-01-01T00:00:00Z の形) ではない (#{value})")
    end
  end

  defp read_rows!(data_dir, kind) do
    results =
      [data_dir, "factory", Atom.to_string(kind), "*.jsonl"]
      |> Path.join()
      |> Path.wildcard()
      |> Enum.sort()
      |> Enum.map(fn full_path ->
        file = Path.relative_to(full_path, data_dir)
        Row.parse(kind, file, MixTask.read_file!(full_path))
      end)

    {Enum.flat_map(results, &elem(&1, 0)), Enum.flat_map(results, &elem(&1, 1))}
  end

  defp stringify_keys(map) when is_map(map),
    do: Map.new(map, fn {key, value} -> {Atom.to_string(key), stringify_keys(value)} end)

  defp stringify_keys(value), do: value
end
