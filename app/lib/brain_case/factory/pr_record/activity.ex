defmodule BrainCase.Factory.PrRecord.Activity do
  @moduledoc """
  PR の記録 (`BrainCase.Factory.PrRecord`) に使う、PR と Issue の出来事を読む。どれも REST API の JSON の配列で、
  ワークフローが全部のページを1つの配列にまとめて渡す。

  - `label_events/1`: Issue の出来事 (`GET /repos/{owner}/{repo}/issues/{issue_number}/events`) のうち、ラベルを付けたもの
  - `comments/1`: PR のコメント (`GET /repos/{owner}/{repo}/issues/{pull_number}/comments`)
  - `commit_authors/1`: PR のコミット (`GET /repos/{owner}/{repo}/pulls/{pull_number}/commits`) の作り手

  どれも GitHub が付ける値なので、工場のエージェントは書き換えられない (コメントの本文は書いた人のもの)。

  公開の API (ソフトウェアアーキテクチャの ADR の決まり3): 工場の Mix のタスク (`mix brain_case.factory.*`) から呼ぶ。
  """

  alias BrainCase.Factory.RecordInput

  @typedoc "ラベルを付けた出来事。label: ラベルの名前。at: 付けた時刻"
  @type label_event :: %{label: String.t(), at: DateTime.t()}

  @typedoc """
  コメント。body: 本文。user_type: 書いた人の種類 (`User`、`Bot` など)。
  association: 書いた人とリポジトリの関係 (`OWNER`、`MEMBER`、`COLLABORATOR` など)。at: 書いた時刻
  """
  @type comment :: %{
          body: String.t(),
          user_type: String.t() | nil,
          association: String.t() | nil,
          at: DateTime.t()
        }

  @doc "Issue の出来事の JSON から、ラベルを付けた出来事だけを読む (ほかの出来事は読まずに除く)"
  @spec label_events(String.t()) :: {:ok, [label_event()]} | {:error, String.t()}
  def label_events(json) do
    with {:ok, events} <- RecordInput.list(json, "issue_events") do
      events
      |> Enum.filter(&(&1["event"] == "labeled"))
      |> RecordInput.map_all("issue_events", &parse_label_event/2)
    end
  end

  defp parse_label_event(event, what) do
    with {:ok, label} <- RecordInput.object_field(event, "label", what),
         {:ok, name} <- RecordInput.string(label, "name", "#{what}.label"),
         {:ok, at} <- RecordInput.time(event, "created_at", what) do
      {:ok, %{label: name, at: at}}
    end
  end

  @doc "PR のコメントの JSON を読む"
  @spec comments(String.t()) :: {:ok, [comment()]} | {:error, String.t()}
  def comments(json) do
    with {:ok, comments} <- RecordInput.list(json, "comments") do
      RecordInput.map_all(comments, "comments", &parse_comment/2)
    end
  end

  defp parse_comment(comment, what) do
    with {:ok, body} <- RecordInput.optional_string(comment, "body", what),
         {:ok, association} <- RecordInput.optional_string(comment, "author_association", what),
         {:ok, at} <- RecordInput.time(comment, "created_at", what) do
      {:ok,
       %{
         body: body || "",
         user_type: user_type(comment["user"]),
         association: association,
         at: at
       }}
    end
  end

  defp user_type(%{"type" => type}) when is_binary(type), do: type
  defp user_type(_user), do: nil

  @doc """
  PR のコミットの JSON から、コミットの作り手のログイン名を読む。GitHub のアカウントにつながらないコミットは nil にする
  """
  @spec commit_authors(String.t()) :: {:ok, [String.t() | nil]} | {:error, String.t()}
  def commit_authors(json) do
    with {:ok, commits} <- RecordInput.list(json, "commits") do
      {:ok, Enum.map(commits, &author_login/1)}
    end
  end

  defp author_login(%{"author" => %{"login" => login}}) when is_binary(login), do: login
  defp author_login(_commit), do: nil
end
