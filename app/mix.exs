defmodule BrainCase.MixProject do
  use Mix.Project

  # 品質ゲートの値は docs/policy/quality.md の既定 (カバレッジは全体の行で 90%)。
  # 下げる変更は「品質ゲートを緩める変更」として、理由を書いて PR で人が承認する。
  # テストが1件もないと、mix test --cover はカバレッジを測らずに成功で終わる。
  # test/brain_case_test.exs を消すと、カバレッジのゲートが効かなくなる。
  @coverage_threshold 90

  def project do
    [
      app: :brain_case,
      version: "0.1.0",
      elixir: "~> 1.20",
      start_permanent: Mix.env() == :prod,
      elixirc_paths: elixirc_paths(Mix.env()),
      deps: deps(),
      aliases: aliases(),
      test_coverage: [summary: [threshold: @coverage_threshold]],
      dialyzer: [
        # 解析の結果 (PLT) は priv/plts に置き、CI でキャッシュする
        plt_local_path: "priv/plts",
        plt_core_path: "priv/plts",
        # mix タスク (lib/mix/tasks) と、その共通の処理 (BrainCase.Factory.MixTask) が使う Mix を、解析に入れる
        plt_add_apps: [:mix],
        # 既定の検査に足す。型の検査が弱い分を補う (技術スタックの ADR の「照らした基準: クオリティ」)
        flags: [:unmatched_returns, :error_handling, :extra_return, :missing_return]
      ]
    ]
  end

  def application do
    [
      extra_applications: [:logger]
    ]
  end

  # テストだけで使う部品は、test の環境でだけコンパイルする
  # 工場の守りのコードのテストが使う部品は、守りの場所 (test/brain_case/factory/) の中に置く
  # (工場の判断の ADR。守りの場所の外の部品を変えて、守りのテストを弱められないようにする)
  defp elixirc_paths(:test), do: ["lib", "test/brain_case/factory/support"]
  defp elixirc_paths(_env), do: ["lib"]

  def cli do
    # mix format は test の環境で動かす。.formatter.exs の import_deps で、テストだけの依存 (StreamData) の
    # check all と gen all の書式を読むため (CI の elixir / format も test の環境で動く)
    [preferred_envs: [check: :test, format: :test]]
  end

  defp deps do
    [
      # Issue テンプレート (.github/ISSUE_TEMPLATE/*.yml) を読む (BrainCase.Factory.IssueCheck.Template)。
      # Elixir と OTP には YAML を読む機能がない。Elixir で広く使われている yaml_elixir (MIT。中身は yamerl、BSD-2-Clause) にする
      {:yaml_elixir, "~> 2.14"},
      # プロパティベーステスト (入力を作り、どの入力でも成り立つ性質を確かめる)。テストだけで使う。
      # Apache-2.0。調べた結果と選んだ理由は brain/adr/research/2027-01-02-property-based-testing.md (#101)
      {:stream_data, "~> 1.4", only: :test},
      {:credo, "~> 1.7", only: [:dev, :test], runtime: false},
      {:dialyxir, "~> 1.4", only: [:dev, :test], runtime: false}
    ]
  end

  # CI (.github/workflows/elixir.yml) と同じ品質ゲート。手元ではリポジトリの直下で `make check` から動かす
  defp aliases do
    [
      check: [
        "format --check-formatted",
        "compile --warnings-as-errors",
        "credo --strict",
        "dialyzer",
        # 依存するライブラリの脆弱性 (Hex のセキュリティ勧告) と、取り下げられた依存 (brain/adr/2026-12-29-dependency-vulnerabilities.md)
        # hex.audit は Hex (アーカイブ) のタスクで、エイリアスの中からは見つからないため、別のプロセスで動かす
        "cmd mix hex.audit",
        "test --cover --warnings-as-errors"
      ]
    ]
  end
end
