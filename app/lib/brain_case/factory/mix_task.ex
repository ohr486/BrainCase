defmodule BrainCase.Factory.MixTask do
  @moduledoc """
  工場の Mix のタスクに共通の処理。GitHub のイベントを読むタスク (`mix brain_case.factory.check_issue`、
  `check_checklist`、`fill_checklist`) に限らず、記録のタスク (`mix brain_case.factory.record_agent_runs`、
  `record_pull_request`、`record_activity`、`append_records`、`count_records`、`count_activity`) も使う。引数と期間の読み取り、入力のファイルと記録の行の読み込み、
  結果の JSON の書き出しを、ここの1か所に置き、1つだけを直してずれないようにする。

  名前は、Mix のタスクの behaviour (`Mix.Task`) ではなく、Mix のタスクから呼ぶ共通の処理であることを表す。

  どの関数も、誤りは `Mix.raise/1` で知らせる (Mix のタスクを失敗で終わらせる)。

  Mix に頼るので、Mix のタスクの外 (リリースした後の実行など) からは呼ばない。
  判定の処理 (`BrainCase.Factory.IssueCheck`、`BrainCase.Factory.IssueChecklist`) は Mix に頼らず、結果を値で返す。

  外側の部品 (ソフトウェアアーキテクチャの ADR の決まり5): Mix のタスクが共通で使う、ファイルの読み書きと
  エラーの出し方だけを置き、判断は置かない。判断のモジュールと混ぜない。

  公開の API (同じ ADR の決まり3): 工場の機能 (`BrainCase.Factory`) の外にある、
  工場の Mix のタスク (`mix brain_case.factory.*`) から呼ぶ。
  """

  alias BrainCase.Factory.Record
  alias BrainCase.Factory.Record.Row

  # 期間の時刻の形 (`2027-01-01T00:00:00Z`)
  @time ~r/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}Z$/

  @doc """
  引数を読む。`switches` には、`required` に挙げた引数を含める。

  知らない引数があるか、`required` の引数のどれかがないときは、`usage` を添えて止める。

  `required` に既定の値は置かず、どのタスクも `@required` で渡す (#162)。要る引数はタスクごとに違い、
  既定があると、既定に頼るタスクだけ、要る引数をタスクの中で読めなくなるため。
  """
  @spec parse_args!([String.t()], keyword(), String.t(), [atom()]) :: keyword()
  def parse_args!(args, switches, usage, required) do
    case OptionParser.parse(args, strict: switches) do
      {opts, [], []} ->
        if Enum.all?(required, &opts[&1]),
          do: opts,
          else: Mix.raise("#{Enum.map_join(required, " と ", &flag/1)} が要る。使い方: #{usage}")

      {_opts, _rest, invalid} ->
        Mix.raise("知らない引数がある (#{inspect(invalid)})。使い方: #{usage}")
    end
  end

  @doc """
  入力のファイル (GitHub のイベント、API の結果の JSON、記録など) を読む。読めないときは、パスと理由を添えて止める。

  ファイルの種類ごとに関数を分けない (#162)。誤りの文のパスで、どのファイルを読めなかったかが分かるため。
  """
  @spec read_file!(Path.t()) :: String.t()
  def read_file!(path) do
    case File.read(path) do
      {:ok, content} -> content
      {:error, reason} -> Mix.raise("#{path}: ファイルを読めない (#{:file.format_error(reason)})")
    end
  end

  @doc "`{:ok, value}` なら `value` を返し、`{:error, message}` なら `message` で止める。"
  @spec ok!({:ok, value} | {:error, String.t()}) :: value when value: term()
  def ok!({:ok, value}), do: value
  def ok!({:error, message}), do: Mix.raise(message)

  @doc """
  結果を JSON で `path` に書き、`"<name>: <status>"` を Mix のシェルに出す。

  `result` は `"status"` を持つマップ。
  """
  @spec write_result!(Path.t(), %{required(String.t()) => term()}, String.t()) :: :ok
  def write_result!(path, %{"status" => status} = result, name) do
    File.write!(path, JSON.encode!(result))
    Mix.shell().info("#{name}: #{status}")
  end

  @doc """
  期間の引数 (`--from` と `--to`) を読み、`{from, to}` を返す。どちらも UTC の ISO 8601 の時刻
  (`2027-01-01T00:00:00Z` の形。記録の時刻と同じ形) で、始まりが終わりより前でなければ止める。

  期間を受け取るタスク (`record_activity`、`count_records`、`count_activity`) で、確かめ方と誤りの文をそろえる。
  """
  @spec period!(String.t(), String.t()) :: {DateTime.t(), DateTime.t()}
  def period!(from, to) do
    from = time!(from, "--from")
    to = time!(to, "--to")

    if DateTime.compare(from, to) == :lt,
      do: {from, to},
      else: Mix.raise("--from が --to より前ではない")
  end

  defp time!(value, flag) do
    with true <- Regex.match?(@time, value),
         {:ok, time, 0} <- DateTime.from_iso8601(value) do
      time
    else
      _other -> Mix.raise("#{flag} が UTC の時刻 (2027-01-01T00:00:00Z の形) ではない (#{value})")
    end
  end

  @doc """
  記録のディレクトリ (`data_dir`。記録だけのブランチを取り出した場所の `brain/data`) から、記録の種類 (`kind`) の
  月ごとのファイル (`*.jsonl`) をすべて読み、構造体にした行と、数えなかった行を返す (`BrainCase.Factory.Record.Row`)。

  期間の月のファイルだけを読むことはしない (工場の PR は実装の後の月に閉じることがあり、利用状況は期間の外の出来事も
  見て数えることがあるため)。ディレクトリがなければ、記録がないものとして空を返す。
  """
  @spec read_rows!(Path.t(), Record.kind()) ::
          {[Row.AgentRun.t()] | [Row.PullRequest.t()] | [Row.ActivityEvent.t()], [Row.ignored()]}
  def read_rows!(data_dir, kind) do
    results =
      [data_dir, Record.directory(kind), "*.jsonl"]
      |> Path.join()
      |> Path.wildcard()
      |> Enum.sort()
      |> Enum.map(fn full_path ->
        file = Path.relative_to(full_path, data_dir)
        Row.parse(kind, file, read_file!(full_path))
      end)

    {Enum.flat_map(results, &elem(&1, 0)), Enum.flat_map(results, &elem(&1, 1))}
  end

  # :output_body -> "--output-body" (OptionParser と同じ変え方)
  defp flag(name), do: "--" <> String.replace(Atom.to_string(name), "_", "-")
end
