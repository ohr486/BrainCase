defmodule BrainCase.Factory.Record do
  @moduledoc """
  工場の実行の記録の行の形と、記録のファイルに書き足す行を決める。

  形の正本は templates/brain/README.md の「工場の実行の記録」である。記録は2種類ある。

  - `:runs` (エージェントの実行の記録): 工場のエージェントの実行が1回終わるたびに1行
  - `:prs` (PR の記録): 工場の PR が閉じたときに1行

  - ファイルは、種類ごとのディレクトリの、月ごとの JSON Lines (`factory/runs/2027-01.jsonl` など。記録のディレクトリ
    `brain/data/` からの相対のパス)。月は、記録の時刻 (`:runs` は `finished_at`、`:prs` は `closed_at`) の UTC の月
  - 書き足すだけにし、書いた行は変えない。同じ鍵の行は2回書かない。鍵は、`:runs` は `run_id`、`run_attempt`、
    `job_type` の組、`:prs` は `pr_number` と `closed_at` の組 (閉じた後に開き直して、また閉じたときは、別の行になる)。
    ワークフローを動かし直しても、同じ行が増えない
  - 項目は、正本の表の順に並べる

  ファイルを読むことと書くことは、Mix のタスク (`mix brain_case.factory.append_records`) がする。ここは値だけを扱う。

  公開の API (ソフトウェアアーキテクチャの ADR の決まり3): 工場の機能 (`BrainCase.Factory`) の外にある、
  工場の Mix のタスク (`mix brain_case.factory.*`) と、記録の行を作るモジュールから呼ぶ。
  """

  # 記録の形の版 (templates/brain/README.md)。項目を足す、消す、意味を変えるときに上げる
  @schema 1

  # 工場の GitHub App のログイン名 (brain/policy/constraints-and-settings.md)。工場の PR と、工場のコミットを見分ける。
  # 工場のワークフロー (factory-merged.yml など) の条件と同じ値にする
  @factory_login "braincase-factory[bot]"

  @run_fields ~w(schema issue_number pr_number run_id run_attempt job_type result turns cost_usd model
                 started_at finished_at)
  @pr_fields ~w(schema issue_number pr_number merged fix_requests human_pushes ready_at opened_at
                checks_passed_at closed_at)

  # 月を読む時刻の形 (`2027-01-01T00:00:00Z`)
  @time ~r/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}Z$/

  @typedoc "記録の種類。`:runs` はエージェントの実行の記録、`:prs` は PR の記録"
  @type kind :: :runs | :prs

  @typedoc "記録の1行。鍵は項目の名前"
  @type t :: %{required(String.t()) => term()}

  @doc "記録の形の版"
  @spec schema() :: pos_integer()
  def schema, do: @schema

  @doc "工場の GitHub App のログイン名"
  @spec factory_login() :: String.t()
  def factory_login, do: @factory_login

  @doc "記録の項目の名前 (正本の表の順)"
  @spec fields(kind()) :: [String.t()]
  def fields(:runs), do: @run_fields
  def fields(:prs), do: @pr_fields

  @doc "記録の種類の名前 (`runs` か `prs`) を読む"
  @spec parse_kind(String.t()) :: {:ok, kind()} | {:error, String.t()}
  def parse_kind("runs"), do: {:ok, :runs}
  def parse_kind("prs"), do: {:ok, :prs}
  def parse_kind(other), do: {:error, "記録の種類が runs でも prs でもない (#{inspect(other)})"}

  @doc """
  記録を、書くファイルごとに分ける。ファイルは記録のディレクトリからの相対のパスで、順番は変えない。

  記録の形が違えば、エラーにする (何も書かない)。
  """
  @spec group(kind(), [t()]) :: {:ok, [{String.t(), [t()]}]} | {:error, String.t()}
  def group(kind, records) do
    with :ok <- validate(kind, records) do
      groups =
        records
        |> Enum.group_by(&path(kind, &1))
        |> Enum.sort_by(fn {path, _records} -> path end)

      {:ok, groups}
    end
  end

  @doc """
  記録のファイルの今の中身 (`existing`) に、まだない記録の行を返す。どれもすでにあれば、空のリストを返す。

  今の中身の行が読めなければ、エラーにする (壊れたファイルに書き足さない)。
  """
  @spec new_lines(kind(), [t()], String.t()) :: {:ok, [String.t()]} | {:error, String.t()}
  def new_lines(kind, records, existing) do
    with :ok <- validate(kind, records),
         {:ok, keys} <- existing_keys(kind, existing) do
      {lines, _keys} = Enum.flat_map_reduce(records, keys, &new_line(kind, &1, &2))
      {:ok, lines}
    end
  end

  defp new_line(kind, record, seen) do
    key = key(kind, record)

    if MapSet.member?(seen, key),
      do: {[], seen},
      else: {[encode(kind, record)], MapSet.put(seen, key)}
  end

  @doc "記録を、項目を正本の順に並べた1行の JSON にする"
  @spec encode(kind(), t()) :: String.t()
  def encode(kind, record) do
    body =
      Enum.map_join(fields(kind), ",", fn field ->
        JSON.encode!(field) <> ":" <> JSON.encode!(Map.fetch!(record, field))
      end)

    "{" <> body <> "}"
  end

  defp path(kind, record) do
    <<month::binary-size(7), _rest::binary>> = Map.fetch!(record, time_field(kind))
    "factory/#{kind}/#{month}.jsonl"
  end

  defp time_field(:runs), do: "finished_at"
  defp time_field(:prs), do: "closed_at"

  defp key(:runs, record), do: {record["run_id"], record["run_attempt"], record["job_type"]}
  defp key(:prs, record), do: {record["pr_number"], record["closed_at"]}

  defp validate(kind, records) do
    case Enum.find_index(records, &(not valid?(kind, &1))) do
      nil -> :ok
      index -> {:error, "記録の #{index} 番目が、#{kind} の記録の形ではない"}
    end
  end

  defp valid?(kind, record) when is_map(record) do
    Enum.sort(Map.keys(record)) == Enum.sort(fields(kind)) and record["schema"] == @schema and
      time?(record[time_field(kind)])
  end

  defp valid?(_kind, _record), do: false

  defp time?(value), do: is_binary(value) and Regex.match?(@time, value)

  defp existing_keys(kind, existing) do
    existing
    |> String.split("\n")
    |> Enum.with_index(1)
    |> Enum.reject(fn {line, _number} -> String.trim(line) == "" end)
    |> Enum.reduce_while({:ok, MapSet.new()}, fn {line, number}, {:ok, keys} ->
      case JSON.decode(line) do
        {:ok, record} when is_map(record) -> {:cont, {:ok, MapSet.put(keys, key(kind, record))}}
        _other -> {:halt, {:error, "記録のファイルの #{number} 行目が、JSON のオブジェクトとして読めない"}}
      end
    end)
  end
end
