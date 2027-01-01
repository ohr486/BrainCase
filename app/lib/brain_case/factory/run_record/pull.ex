defmodule BrainCase.Factory.RunRecord.Pull do
  @moduledoc """
  PR の一覧 (REST API の `GET /repos/{owner}/{repo}/pulls?state=all` の JSON の配列) を読み、構造体にする。

  実装の実行の記録で、実行中にできた PR を探すのに使う (`BrainCase.Factory.RunRecord`)。
  実装のジョブが PR の番号を知るのはエージェントが動いた後なので、ジョブの情報 (`BrainCase.Factory.RunRecord.Meta`)
  には書けない。PR の作り手、ブランチの名前、作った時刻は GitHub が付けるので、エージェントは書き換えられない。

  公開の API (ソフトウェアアーキテクチャの ADR の決まり3): 工場の Mix のタスク (`mix brain_case.factory.*`) から呼ぶ。
  """

  alias BrainCase.Factory.RecordInput

  @enforce_keys [:number, :author, :head_ref, :created_at]
  defstruct [:number, :author, :head_ref, :created_at]

  @typedoc "number: PR の番号。author: 作った人のログイン名。head_ref: PR のブランチ。created_at: 作った時刻"
  @type t :: %__MODULE__{
          number: pos_integer(),
          author: String.t() | nil,
          head_ref: String.t(),
          created_at: DateTime.t()
        }

  @doc "PR の一覧の JSON を読み、構造体のリストを返す"
  @spec parse_list(String.t()) :: {:ok, [t()]} | {:error, String.t()}
  def parse_list(json) do
    with {:ok, pulls} <- RecordInput.list(json, "pulls") do
      RecordInput.map_all(pulls, "pulls", &parse_pull/2)
    end
  end

  @doc "PR の JSON のオブジェクトを1つ読む"
  @spec parse_pull(map(), String.t()) :: {:ok, t()} | {:error, String.t()}
  def parse_pull(pull, what) do
    with {:ok, number} <- RecordInput.pos_integer(pull, "number", what),
         {:ok, head} <- RecordInput.object_field(pull, "head", what),
         {:ok, head_ref} <- RecordInput.string(head, "ref", "#{what}.head"),
         {:ok, created_at} <- RecordInput.time(pull, "created_at", what) do
      {:ok,
       %__MODULE__{
         number: number,
         author: login(pull["user"]),
         head_ref: head_ref,
         created_at: created_at
       }}
    end
  end

  defp login(%{"login" => login}) when is_binary(login), do: login
  defp login(_user), do: nil
end
