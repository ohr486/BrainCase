defmodule Mix.Tasks.BrainCase.Version do
  @shortdoc "BrainCase の版を出す"

  @moduledoc """
  BrainCase の版 (`BrainCase.version/0`。`app/mix.exs` の `version` と同じ文字列) を 1 行で出す。

      mix brain_case.version

  引数はとらない。引数を渡したときは、使い方を示して失敗で終わる。
  """

  use Mix.Task

  # アプリを読み込んで (動かさずに)、Application.spec/2 で版を読めるようにする
  @requirements ["app.config"]

  @usage "mix brain_case.version"

  @impl Mix.Task
  def run([]), do: Mix.shell().info(BrainCase.version())

  def run(args),
    do: Mix.raise("知らない引数がある (#{inspect(args)})。使い方: #{@usage}")
end
