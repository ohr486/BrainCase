defmodule BrainCaseTest do
  use ExUnit.Case, async: true

  # テストが1件もないと、mix test --cover はカバレッジを測らずに成功で終わる (app/mix.exs のコメント)。
  # このテストは、カバレッジのゲートを効かせておくためにも置いている。
  test "BrainCase モジュールを読み込める" do
    assert Code.ensure_loaded?(BrainCase)
  end
end
