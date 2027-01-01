defmodule BrainCase.Factory.Record.GitHub.PullRequest do
  @moduledoc """
  PR (REST API の `GET /repos/{owner}/{repo}/pulls/{pull_number}`) と、PR の一覧 (`GET /repos/{owner}/{repo}/pulls`
  の配列) の JSON を読み、構造体にする。どちらの JSON にも、ここで読む項目がある。

  - エージェントの実行の記録 (`BrainCase.Factory.Record.AgentRun`) では、実装の実行中にできた PR を、PR の一覧から探す
  - PR の記録 (`BrainCase.Factory.Record.PullRequest`) では、閉じた PR を1つ読む

  PR の作り手、ブランチの名前、時刻は GitHub が付けるので、工場のエージェントは書き換えられない。

  公開の API (ソフトウェアアーキテクチャの ADR の決まり3): 記録の Mix のタスク (`mix brain_case.factory.*`) から呼ぶ。
  """

  alias BrainCase.Factory.Record.Input

  @enforce_keys [:number, :author, :head_ref, :merged, :created_at, :closed_at]
  defstruct [:number, :author, :head_ref, :merged, :created_at, :closed_at]

  @typedoc """
  - number: PR の番号
  - author: 作った人のログイン名 (分からなければ nil)
  - head_ref: PR のブランチ
  - merged: マージしたか (`merged_at` があるか)
  - created_at: PR を作った時刻
  - closed_at: PR を閉じた時刻 (まだ閉じていなければ nil)
  """
  @type t :: %__MODULE__{
          number: pos_integer(),
          author: String.t() | nil,
          head_ref: String.t(),
          merged: boolean(),
          created_at: DateTime.t(),
          closed_at: DateTime.t() | nil
        }

  @doc "PR の JSON を読み、構造体を返す"
  @spec parse(String.t()) :: {:ok, t()} | {:error, String.t()}
  def parse(json) do
    with {:ok, pull} <- Input.object(json, "pull") do
      parse_pull(pull, "pull")
    end
  end

  @doc "PR の一覧の JSON を読み、構造体のリストを返す"
  @spec parse_list(String.t()) :: {:ok, [t()]} | {:error, String.t()}
  def parse_list(json) do
    with {:ok, pulls} <- Input.list(json, "pulls") do
      Input.map_all(pulls, "pulls", &parse_pull/2)
    end
  end

  defp parse_pull(pull, what) do
    with {:ok, number} <- Input.pos_integer(pull, "number", what),
         {:ok, head} <- Input.object_field(pull, "head", what),
         {:ok, head_ref} <- Input.string(head, "ref", "#{what}.head"),
         {:ok, merged_at} <- Input.optional_time(pull, "merged_at", what),
         {:ok, created_at} <- Input.time(pull, "created_at", what),
         {:ok, closed_at} <- Input.optional_time(pull, "closed_at", what) do
      {:ok,
       %__MODULE__{
         number: number,
         author: login(pull["user"]),
         head_ref: head_ref,
         merged: merged_at != nil,
         created_at: created_at,
         closed_at: closed_at
       }}
    end
  end

  defp login(%{"login" => login}) when is_binary(login), do: login
  defp login(_user), do: nil
end
