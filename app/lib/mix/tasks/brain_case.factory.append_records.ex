defmodule Mix.Tasks.BrainCase.Factory.AppendRecords do
  @shortdoc "工場の実行の記録の行を、記録のファイルに書き足す"

  @moduledoc """
  `mix brain_case.factory.record_agent_runs`、`mix brain_case.factory.record_pull_request`、
  `mix brain_case.factory.record_activity` が作った記録の行を、記録のファイルに書き足す (BrainCase.Factory.Record)。

      mix brain_case.factory.append_records --kind agent_runs --records records.json --data-dir brain/data \\
        --output result.json

  - `--kind`: 記録の種類 (`agent_runs`、`pull_requests`、`activity_events`)
  - `--records`: 記録の行を作ったタスクの結果の JSON (`records` を読む)
  - `--data-dir`: 記録のディレクトリ (記録だけのブランチを取り出した場所の `brain/data`)

  月ごとのファイル (`factory/agent_runs/2027-01.jsonl`、`activity/events/2027-01.jsonl` など) に、まだない行だけを書き足す。同じ行がもうあれば書かない
  (ワークフローを動かし直しても、同じ行が増えない)。ファイルやディレクトリがなければ作る。
  コミットと push はワークフローがする。

  結果を `--output` の JSON に書く。

      {"status": "appended" | "unchanged", "appended": 書き足した行の数, "files": [書き足したファイル, ...]}

  記録の行の形が違うか、今のファイルの行が読めないときは、何も書かずに失敗で終わる。
  """

  use Mix.Task

  alias BrainCase.Factory.MixTask
  alias BrainCase.Factory.Record

  @switches [kind: :string, records: :string, data_dir: :string, output: :string]
  @required [:kind, :records, :data_dir, :output]
  @usage "mix brain_case.factory.append_records --kind <agent_runs、pull_requests、activity_events> --records <記録の行の JSON> " <>
           "--data-dir <記録のディレクトリ> --output <結果の JSON>"

  @impl Mix.Task
  def run(args) do
    opts = MixTask.parse_args!(args, @switches, @usage, @required)

    kind = opts[:kind] |> Record.parse_kind() |> MixTask.ok!()
    records = read_records!(opts[:records])
    groups = kind |> Record.group(records) |> MixTask.ok!()

    # 先に全部のファイルの書き足す行を決めてから書く (途中のファイルが読めないときに、一部だけを書かない)
    appends =
      for {path, group} <- groups,
          full_path = Path.join(opts[:data_dir], path),
          lines = new_lines!(kind, group, full_path),
          lines != [] do
        {path, full_path, lines}
      end

    Enum.each(appends, fn {_path, full_path, lines} -> append!(full_path, lines) end)

    appended =
      appends |> Enum.map(fn {_path, _full_path, lines} -> length(lines) end) |> Enum.sum()

    MixTask.write_result!(
      opts[:output],
      %{
        "status" => if(appended > 0, do: "appended", else: "unchanged"),
        "appended" => appended,
        "files" => Enum.map(appends, fn {path, _full_path, _lines} -> path end)
      },
      "append records"
    )
  end

  defp read_records!(path) do
    case path |> MixTask.read_file!() |> JSON.decode() do
      {:ok, %{"records" => records}} when is_list(records) -> records
      _other -> Mix.raise("#{path}: 記録の行の JSON に、records の配列がない")
    end
  end

  defp new_lines!(kind, records, full_path) do
    existing = if File.exists?(full_path), do: MixTask.read_file!(full_path), else: ""

    case Record.new_lines(kind, records, existing) do
      {:ok, lines} -> lines
      {:error, message} -> Mix.raise("#{full_path}: #{message}")
    end
  end

  defp append!(full_path, lines) do
    File.mkdir_p!(Path.dirname(full_path))

    # 今のファイルの終わりに改行がなければ、足してから書く (前の行とつながらないように)
    prefix =
      case File.read(full_path) do
        {:ok, ""} -> ""
        {:ok, content} -> if String.ends_with?(content, "\n"), do: "", else: "\n"
        {:error, :enoent} -> ""
      end

    File.write!(full_path, prefix <> Enum.join(lines, "\n") <> "\n", [:append])
  end
end
