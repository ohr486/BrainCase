defmodule BrainCase.Factory.Record.GitHub.Comment do
  @moduledoc """
  PR のコメント (REST API の `GET /repos/{owner}/{repo}/issues/{pull_number}/comments` の JSON の配列) を読み、
  構造体にする。

  PR の記録 (`BrainCase.Factory.Record.PullRequest`) で、人が工場に修正を頼んだ回数を数えるのに使う。

  公開の API (ソフトウェアアーキテクチャの ADR の決まり3): 記録の Mix のタスク (`mix brain_case.factory.*`) から呼ぶ。
  """

  alias BrainCase.Factory.Record.Input

  @enforce_keys [:body, :user_type, :association, :at]
  defstruct [:body, :user_type, :association, :at]

  @typedoc """
  body: 本文 (ないときは空の文字列)。user_type: 書いた人の種類 (`User`、`Bot` など)。
  association: 書いた人とリポジトリの関係 (`OWNER`、`MEMBER`、`COLLABORATOR` など)。at: 書いた時刻
  """
  @type t :: %__MODULE__{
          body: String.t(),
          user_type: String.t() | nil,
          association: String.t() | nil,
          at: DateTime.t()
        }

  @doc "PR のコメントの JSON を読み、構造体のリストを返す"
  @spec parse_list(String.t()) :: {:ok, [t()]} | {:error, String.t()}
  def parse_list(json) do
    with {:ok, comments} <- Input.list(json, "comments") do
      Input.map_all(comments, "comments", &parse_comment/2)
    end
  end

  defp parse_comment(comment, what) do
    with {:ok, body} <- Input.optional_string(comment, "body", what),
         {:ok, association} <- Input.optional_string(comment, "author_association", what),
         {:ok, at} <- Input.time(comment, "created_at", what) do
      {:ok,
       %__MODULE__{
         body: body || "",
         user_type: user_type(comment["user"]),
         association: association,
         at: at
       }}
    end
  end

  defp user_type(%{"type" => type}) when is_binary(type), do: type
  defp user_type(_user), do: nil
end
