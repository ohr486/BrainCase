defmodule BrainCaseTest do
  use ExUnit.Case, async: true

  # テストが1件もないと、mix test --cover はカバレッジを測らずに成功で終わる (app/mix.exs のコメント)。
  # このテストは、カバレッジのゲートを効かせておくためにも置いている。
  test "BrainCase モジュールを読み込める" do
    assert Code.ensure_loaded?(BrainCase)
  end

  test "version/0 は mix.exs の version と同じ文字列を返す" do
    assert BrainCase.version() == Mix.Project.config()[:version]
  end
end
