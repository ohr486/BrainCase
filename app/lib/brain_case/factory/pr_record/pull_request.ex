defmodule BrainCase.Factory.PrRecord.PullRequest do
  @moduledoc """
  閉じた PR (REST API の `GET /repos/{owner}/{repo}/pulls/{pull_number}` の JSON) から、PR の記録
  (`BrainCase.Factory.PrRecord`) に使うものを読み、構造体にする。

  公開の API (ソフトウェアアーキテクチャの ADR の決まり3): 工場の Mix のタスク (`mix brain_case.factory.*`) から呼ぶ。
  """

  alias BrainCase.Factory.RecordInput

  @enforce_keys [:number, :author, :head_ref, :merged, :created_at, :closed_at]
  defstruct [:number, :author, :head_ref, :merged, :created_at, :closed_at]

  @typedoc """
  - number: PR の番号
  - author: 作った人のログイン名
  - head_ref: PR のブランチ
  - merged: マージしたか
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
    what = "pull"

    with {:ok, pull} <- RecordInput.object(json, what),
         {:ok, number} <- RecordInput.pos_integer(pull, "number", what),
         {:ok, head} <- RecordInput.object_field(pull, "head", what),
         {:ok, head_ref} <- RecordInput.string(head, "ref", "#{what}.head"),
         {:ok, merged} <- RecordInput.boolean(pull, "merged", what),
         {:ok, created_at} <- RecordInput.time(pull, "created_at", what),
         {:ok, closed_at} <- RecordInput.optional_time(pull, "closed_at", what) do
      {:ok,
       %__MODULE__{
         number: number,
         author: login(pull["user"]),
         head_ref: head_ref,
         merged: merged,
         created_at: created_at,
         closed_at: closed_at
       }}
    end
  end

  defp login(%{"login" => login}) when is_binary(login), do: login
  defp login(_user), do: nil
end
