defmodule BrainCase.MixProject do
  use Mix.Project

  # 品質ゲートの値は docs/policy/quality.md の既定 (カバレッジは全体の行で 90%)。
  # 下げる変更は「品質ゲートを緩める変更」として、理由を書いて PR で人が承認する。
  @coverage_threshold 90

  def project do
    [
      app: :brain_case,
      version: "0.1.0",
      elixir: "~> 1.20",
      start_permanent: Mix.env() == :prod,
      deps: deps(),
      aliases: aliases(),
      test_coverage: [summary: [threshold: @coverage_threshold]],
      dialyzer: [
        # 解析の結果 (PLT) は priv/plts に置き、CI でキャッシュする
        plt_local_path: "priv/plts",
        plt_core_path: "priv/plts"
      ]
    ]
  end

  def application do
    [
      extra_applications: [:logger]
    ]
  end

  def cli do
    [preferred_envs: [check: :test]]
  end

  defp deps do
    [
      {:credo, "~> 1.7", only: [:dev, :test], runtime: false},
      {:dialyxir, "~> 1.4", only: [:dev, :test], runtime: false}
    ]
  end

  # CI (.github/workflows/elixir.yml) と同じ品質ゲートを、手元で `mix check` で動かす (app/ で動かす)
  defp aliases do
    [
      check: [
        "format --check-formatted",
        "compile --warnings-as-errors --force",
        "credo --strict",
        "dialyzer",
        "test --cover"
      ]
    ]
  end
end
