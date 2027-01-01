defmodule BrainCase.Factory.Record.GitHub.Commit do
  @moduledoc """
  PR のコミット (REST API の `GET /repos/{owner}/{repo}/pulls/{pull_number}/commits` の JSON の配列) を読み、
  構造体にする。

  PR の記録 (`BrainCase.Factory.Record.PullRequest`) で、工場の App のほかが足したコミットを数えるのに使う。

  公開の API (ソフトウェアアーキテクチャの ADR の決まり3): 記録の Mix のタスク (`mix brain_case.factory.*`) から呼ぶ。
  """

  alias BrainCase.Factory.Record.Input

  @enforce_keys [:author]
  defstruct [:author]

  @typedoc "author: コミットの作り手のログイン名。GitHub のアカウントにつながらないコミットは nil"
  @type t :: %__MODULE__{author: String.t() | nil}

  @doc "PR のコミットの JSON を読み、構造体のリストを返す"
  @spec parse_list(String.t()) :: {:ok, [t()]} | {:error, String.t()}
  def parse_list(json) do
    with {:ok, commits} <- Input.list(json, "commits") do
      {:ok, Enum.map(commits, &%__MODULE__{author: author(&1)})}
    end
  end

  defp author(%{"author" => %{"login" => login}}) when is_binary(login), do: login
  defp author(_commit), do: nil
end
