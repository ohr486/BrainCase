defmodule BrainCase.Factory.MixTask do
  @moduledoc """
  工場の mix のタスク (`mix brain_case.factory.*`) に共通の処理。読む入力の種類 (GitHub のイベント、
  工場の実行の記録の入力など) には頼らない。

  Issue の検査のタスク (`mix brain_case.factory.check_issue`、`check_checklist`、`fill_checklist`) と、
  記録のタスク (`mix brain_case.factory.record_agent_runs`、`record_pull_request`、`append_records`) が使う。
  引数の読み取り、入力のファイルの読み込み、結果の JSON の書き出しを、ここの1か所に置き、
  1つだけを直してずれないようにする。

  名前は、Mix のタスクの behaviour (`Mix.Task`) ではなく、工場の mix のタスクから呼ぶ共通の処理であることを表す。

  どの関数も、誤りは `Mix.raise/1` で知らせる (mix のタスクを失敗で終わらせる)。

  mix のタスクからだけ呼ぶ。Mix に頼るので、mix のタスクの外 (リリースした後の実行など) からは呼ばない。
  判定の処理 (`BrainCase.Factory.IssueCheck`、`BrainCase.Factory.IssueChecklist`) は Mix に頼らず、結果を値で返す。

  外側の部品 (ソフトウェアアーキテクチャの ADR の決まり5): Mix のタスクが共通で使う、ファイルの読み書きと
  エラーの出し方だけを置き、判断は置かない。判断のモジュールと混ぜない。

  公開の API (同じ ADR の決まり3): 工場の機能 (`BrainCase.Factory`) の外にある、
  工場の Mix のタスク (`mix brain_case.factory.*`) から呼ぶ。
  """

  @doc """
  引数を読む。`switches` には、`required` に挙げた引数 (既定は `event: :string` と `output: :string`) を含める。

  知らない引数があるか、`required` の引数のどれかがないときは、`usage` を添えて止める。
  """
  @spec parse_args!([String.t()], keyword(), String.t(), [atom()]) :: keyword()
  def parse_args!(args, switches, usage, required \\ [:event, :output]) do
    case OptionParser.parse(args, strict: switches) do
      {opts, [], []} ->
        if Enum.all?(required, &opts[&1]),
          do: opts,
          else: Mix.raise("#{Enum.map_join(required, " と ", &flag/1)} が要る。使い方: #{usage}")

      {_opts, _rest, invalid} ->
        Mix.raise("知らない引数がある (#{inspect(invalid)})。使い方: #{usage}")
    end
  end

  @doc "イベントのファイルを読む。読めないときは止める。"
  @spec read_event!(Path.t()) :: String.t()
  def read_event!(path) do
    case File.read(path) do
      {:ok, json} -> json
      {:error, reason} -> Mix.raise("#{path}: イベントのファイルを読めない (#{:file.format_error(reason)})")
    end
  end

  @doc "入力のファイルを読む。読めないときは止める。"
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

  # :output_body -> "--output-body" (OptionParser と同じ変え方)
  defp flag(name), do: "--" <> String.replace(Atom.to_string(name), "_", "-")
end
