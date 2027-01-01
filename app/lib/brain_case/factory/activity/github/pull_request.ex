defmodule BrainCase.Factory.Activity.GitHub.PullRequest do
  @moduledoc """
  PR の一覧 (REST API の `GET /repos/{owner}/{repo}/pulls?state=all` の JSON の配列) を読み、構造体にする。

  利用状況 (`BrainCase.Factory.Activity`) で、PR がつながる作業の Issue を決めるのに使う。本文は、`Issue: #<番号>` の行の
  番号を読むだけで、構造体にも記録にも残さない (templates/brain/README.md の「利用状況」)。

  公開の API (ソフトウェアアーキテクチャの ADR の決まり3): 利用状況の Mix のタスク (`mix brain_case.factory.record_activity`)
  から呼ぶ。
  """

  alias BrainCase.Factory.Record.Input

  # 本文の、作業の Issue を示す行 (工場への指示と CLAUDE.md の決まり)。最初の1つを読む
  @issue_line ~r/^Issue: #(\d+)\s*$/m

  @enforce_keys [:number, :head_ref, :issue_line, :updated_at]
  defstruct @enforce_keys

  @typedoc """
  number: 番号。head_ref: ブランチの名前。issue_line: 本文の `Issue: #<番号>` の行の番号 (なければ nil)。
  updated_at: 最後に変わった時刻
  """
  @type t :: %__MODULE__{
          number: pos_integer(),
          head_ref: String.t(),
          issue_line: pos_integer() | nil,
          updated_at: DateTime.t()
        }

  @doc "PR の一覧の JSON を読み、構造体のリストを返す"
  @spec parse_list(String.t()) :: Input.result([t()])
  def parse_list(json) do
    with {:ok, pull_requests} <- Input.list(json, "pull_requests") do
      Input.map_all(pull_requests, "pull_requests", &parse_pull_request/2)
    end
  end

  defp parse_pull_request(pull_request, what) do
    with {:ok, number} <- Input.pos_integer(pull_request, "number", what),
         {:ok, head} <- Input.object_field(pull_request, "head", what),
         {:ok, head_ref} <- Input.string(head, "ref", "#{what}.head"),
         {:ok, body} <- Input.optional_string(pull_request, "body", what),
         {:ok, updated_at} <- Input.time(pull_request, "updated_at", what) do
      {:ok,
       %__MODULE__{
         number: number,
         head_ref: head_ref,
         issue_line: issue_line(body || ""),
         updated_at: updated_at
       }}
    end
  end

  defp issue_line(body) do
    case Regex.run(@issue_line, body) do
      [_line, number] -> positive(String.to_integer(number))
      nil -> nil
    end
  end

  defp positive(0), do: nil
  defp positive(number), do: number
end
