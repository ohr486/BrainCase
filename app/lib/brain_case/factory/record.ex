defmodule BrainCase.Factory.Record do
  @moduledoc """
  工場の実行の記録の入口。記録の行の形と、記録のファイルに書き足す行を決める。

  形の正本は templates/brain/README.md の「工場の実行の記録」と「利用状況」である。記録は3種類ある。

  - `:agent_runs` (エージェントの実行の記録): 工場のエージェントの実行が1回終わるたびに1行
  - `:pull_requests` (PR の記録): 工場の PR が閉じたときに1行
  - `:activity_events` (利用状況): GitHub の出来事ごとに1行。行は `BrainCase.Factory.Activity` が作る (取り込みのワークフローは
    `.github/workflows/activity-record.yml`)。書き足すところ (下の3と「記録のファイル」) は、工場の実行の記録と同じにする

  ## 記録の流れと、モジュールの関係

  記録のワークフロー (`.github/workflows/factory-record.yml`) が、工場のワークフローの実行が終わったときと、工場の PR が
  閉じたときに、次の順に動かす。
  Elixir は GitHub に通信しない (工場の判断の ADR)。

  1. ワークフローが、GitHub の API の JSON と、工場のワークフローが書いた JSON (artifact) を集めて、ファイルに置く
  2. 行を作る (記録の種類ごとの Mix のタスク):
     - `mix brain_case.factory.record_agent_runs`: `BrainCase.Factory.Record.AgentRun` が、エージェントの実行の記録の
       行を作る
     - `mix brain_case.factory.record_pull_request`: `BrainCase.Factory.Record.PullRequest` が、PR の記録の行を作る
  3. `mix brain_case.factory.append_records`: このモジュールが、記録のファイルに、まだない行だけを決め、タスクが
     書き足す
  4. ワークフローが、記録だけのブランチに commit して push する (記録の App。このジョブだけが記録の App のトークンを使う)

  行を作るモジュールには、境界で構造体にした入力を渡す (ソフトウェアアーキテクチャの ADR の決まり7)。

  - `BrainCase.Factory.Record.GitHub.*`: GitHub の API の JSON から作る構造体 (工場は書き換えられない)
  - `BrainCase.Factory.Record.Workflow.*`: 工場のワークフローが書く JSON から作る構造体 (ジョブの情報と、
    エージェントの申告)
  - `BrainCase.Factory.Record.Input`: JSON の値の取り出し方 (上の2つと、利用状況の `BrainCase.Factory.Activity.GitHub.*` が使う)

  ## 記録のファイル

  - ファイルは、種類ごとのディレクトリの、月ごとの JSON Lines (`factory/agent_runs/2027-01.jsonl`、
    `activity/events/2027-01.jsonl` など。記録のディレクトリ `brain/data/` からの相対のパス)。月は、記録の時刻
    (`:agent_runs` は `finished_at`、`:pull_requests` は `closed_at`、`:activity_events` は `occurred_at`) の UTC の月
  - 書き足すだけにし、書いた行は変えない。同じ鍵の行は2回書かない。鍵は、`:agent_runs` は `run_id`、`run_attempt`、
    `job_type` の組、`:pull_requests` は `pr_number` と `closed_at` の組 (閉じた後に開き直して、また閉じたときは、
    別の行になる)、`:activity_events` は `event_id`。ワークフローを動かし直しても、同じ行が増えない
  - 項目は、正本の表の順に並べる

  ファイルを読むことと書くことは、Mix のタスク (`mix brain_case.factory.append_records`) がする。ここは値だけを扱う。

  ## 記録を数える

  `mix brain_case.factory.count_records` (手元では `make count-records`) が、記録のファイルを読み、期間を決めて、
  自律度の昇格の条件と工場の指標を数える。数え方の正本は templates/brain/README.md の「数え方」の表である。

  - `BrainCase.Factory.Record.Row`: 記録のファイルの行を構造体にする (数えない行は、理由を添えて返す)
  - `BrainCase.Factory.Record.Count`: 構造体にした行を、期間を決めて数える

  公開の API (ソフトウェアアーキテクチャの ADR の決まり3): 工場の機能 (`BrainCase.Factory`) の外にある、
  記録の Mix のタスク (`mix brain_case.factory.*`) と、記録の行を作るモジュールと、記録の行を読むモジュールから呼ぶ。
  """

  # 記録の形の版 (templates/brain/README.md)。項目を足す、消す、意味を変えるときに上げる
  @schema 1

  # 工場の GitHub App のログイン名 (brain/policy/constraints-and-settings.md)。工場の PR と、工場のコミットを見分ける。
  # 工場のワークフロー (factory-merged.yml など) の条件と同じ値にする
  @factory_login "braincase-factory[bot]"

  # 工場が実装を始めてよい印のラベル (brain/policy/constraints-and-settings.md)。工場のワークフローと同じ値にする
  @ready_label "factory:ready"

  @agent_run_fields ~w(schema issue_number pr_number run_id run_attempt job_type result turns cost_usd model
                 started_at finished_at)
  @pull_request_fields ~w(schema issue_number pr_number merged fix_requests human_pushes ready_at opened_at
                checks_passed_at closed_at)
  @activity_event_fields ~w(schema event_id event kind number actor_role work_issue worker label review_state
                occurred_at)

  # 月を読む時刻の形 (`2027-01-01T00:00:00Z`)
  @time ~r/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}Z$/

  @typedoc """
  記録の種類。`:agent_runs` はエージェントの実行の記録、`:pull_requests` は PR の記録、`:activity_events` は利用状況
  """
  @type kind :: :agent_runs | :pull_requests | :activity_events

  @typedoc "記録の1行。鍵は項目の名前"
  @type t :: %{required(String.t()) => term()}

  @doc "記録の形の版"
  @spec schema() :: pos_integer()
  def schema, do: @schema

  @doc "工場の GitHub App のログイン名"
  @spec factory_login() :: String.t()
  def factory_login, do: @factory_login

  @doc "工場が実装を始めてよい印のラベル"
  @spec ready_label() :: String.t()
  def ready_label, do: @ready_label

  @doc "記録の項目の名前 (正本の表の順)"
  @spec fields(kind()) :: [String.t()]
  def fields(:agent_runs), do: @agent_run_fields
  def fields(:pull_requests), do: @pull_request_fields
  def fields(:activity_events), do: @activity_event_fields

  @doc "記録の種類の名前 (`agent_runs`、`pull_requests`、`activity_events`) を読む"
  @spec parse_kind(String.t()) :: {:ok, kind()} | {:error, String.t()}
  def parse_kind("agent_runs"), do: {:ok, :agent_runs}
  def parse_kind("pull_requests"), do: {:ok, :pull_requests}
  def parse_kind("activity_events"), do: {:ok, :activity_events}

  def parse_kind(other),
    do: {:error, "記録の種類が agent_runs、pull_requests、activity_events のどれでもない (#{inspect(other)})"}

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
    "#{directory(kind)}/#{month}.jsonl"
  end

  @doc "記録の種類のディレクトリ (記録のディレクトリ `brain/data/` からの相対のパス)"
  @spec directory(kind()) :: String.t()
  def directory(:activity_events), do: "activity/events"
  def directory(kind), do: "factory/#{kind}"

  defp time_field(:agent_runs), do: "finished_at"
  defp time_field(:pull_requests), do: "closed_at"
  defp time_field(:activity_events), do: "occurred_at"

  defp key(:agent_runs, record), do: {record["run_id"], record["run_attempt"], record["job_type"]}
  defp key(:pull_requests, record), do: {record["pr_number"], record["closed_at"]}
  defp key(:activity_events, record), do: record["event_id"]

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
