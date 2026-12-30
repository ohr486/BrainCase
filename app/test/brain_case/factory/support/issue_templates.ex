defmodule BrainCase.Factory.Test.IssueTemplates do
  @moduledoc """
  テストで使う、リポジトリの Issue テンプレートと、ワークフローが作る Issue の本文。

  Elixir のプロジェクトは app/ にあり、テンプレートはリポジトリの直下の .github/ にある。
  CI は app/ で動かすので、../.github で読める。手元のコンテナでは、compose.yaml が
  .github を /.github に読み取り専用でつないでいる (/app/../.github = /.github)。
  """

  @doc "リポジトリの Issue テンプレートのディレクトリ"
  @spec dir() :: Path.t()
  def dir, do: Path.join(github_dir(), "ISSUE_TEMPLATE")

  @doc """
  週に1回の audit が落ちたときに .github/scripts/report-audit-failure.sh が作る Issue の本文。

  スクリプトのヒアドキュメント (`body=$(cat <<EOF` から `EOF` まで) を取り出し、
  シェルのエスケープ (\\`) を外す。変数 (${RUN_URL}) は、そのまま残る。
  """
  @spec audit_failure_issue_body() :: String.t()
  def audit_failure_issue_body do
    github_dir()
    |> Path.join("scripts/report-audit-failure.sh")
    |> File.read!()
    |> String.split("\n")
    |> Enum.drop_while(&(&1 != "body=$(cat <<EOF"))
    |> Enum.drop(1)
    |> Enum.take_while(&(&1 != "EOF"))
    |> Enum.join("\n")
    |> String.replace("\\`", "`")
  end

  defp github_dir, do: Path.expand("../.github", File.cwd!())
end
