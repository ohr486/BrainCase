defmodule BrainCase.Factory.IssueCheck.Event do
  @moduledoc """
  GitHub Actions の issues のイベント (GITHUB_EVENT_PATH の JSON) から、確かめる Issue を取り出す。

  使うのは `issue.body`、`issue.labels[].name`、`issue.created_at` だけ。本文は誰でも書ける
  外からの入力なので、形を確かめ、中身は欄に分けて読むだけにする (実行したり、コメントに写したりしない)。

  公開の API (ソフトウェアアーキテクチャの ADR の決まり3): 工場の機能 (`BrainCase.Factory`) の外にある、
  工場の Mix のタスク (`mix brain_case.factory.*`) から呼ぶ。
  """

  alias BrainCase.Factory.IssueCheck.Issue

  @doc "イベントの JSON を読み、Issue (構造体) を返す。ここが外のデータを構造体にする境界 (ADR の決まり7)"
  @spec parse(String.t()) :: {:ok, Issue.t()} | {:error, String.t()}
  def parse(json) do
    with {:ok, event} <- decode(json),
         {:ok, issue} <- fetch_issue(event),
         {:ok, body} <- fetch_body(issue),
         {:ok, labels} <- fetch_labels(issue),
         {:ok, created_at} <- fetch_created_at(issue) do
      {:ok, %Issue{body: body, labels: labels, created_at: created_at}}
    end
  end

  defp decode(json) do
    case JSON.decode(json) do
      {:ok, event} -> {:ok, event}
      {:error, reason} -> {:error, "イベントが JSON として読めない (#{inspect(reason)})"}
    end
  end

  defp fetch_issue(%{"issue" => issue}) when is_map(issue), do: {:ok, issue}
  defp fetch_issue(_event), do: {:error, "イベントに issue がない (issues のイベントではない)"}

  defp fetch_body(%{"body" => body}) when is_binary(body) or is_nil(body), do: {:ok, body}
  defp fetch_body(_issue), do: {:error, "issue.body が文字列でも null でもない"}

  defp fetch_labels(%{"labels" => labels}) when is_list(labels) do
    if Enum.all?(labels, &match?(%{"name" => name} when is_binary(name), &1)) do
      {:ok, Enum.map(labels, & &1["name"])}
    else
      {:error, "issue.labels の形が違う (name を持つオブジェクトのリストではない)"}
    end
  end

  defp fetch_labels(_issue), do: {:error, "issue.labels がリストではない"}

  defp fetch_created_at(%{"created_at" => created_at}) when is_binary(created_at) do
    case DateTime.from_iso8601(created_at) do
      {:ok, datetime, _offset} -> {:ok, datetime}
      {:error, reason} -> {:error, "issue.created_at が日時として読めない (#{reason})"}
    end
  end

  defp fetch_created_at(_issue), do: {:error, "issue.created_at がない"}
end
