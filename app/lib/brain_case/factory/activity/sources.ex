defmodule BrainCase.Factory.Activity.Sources do
  @moduledoc """
  利用状況の行を決める (`BrainCase.Factory.Activity.rows/3`) ための入力。どれも GitHub の API の JSON から作った構造体
  (`BrainCase.Factory.Activity.GitHub.*`)。

  - `issues`: Issue と PR の一覧 (全部。作った出来事と、番号が Issue か PR かと、作業者のラベルに使う)
  - `pull_requests`: PR の一覧 (全部。作業の Issue に使う)
  - `issue_events`: Issue の出来事 (全部。マージと組の `closed` を見分けるため、期間で絞らない)
  - `comments`、`review_comments`、`reviews`: 期間の中に変わったもの (ワークフローが絞って集める)

  公開の API (ソフトウェアアーキテクチャの ADR の決まり3): 利用状況の Mix のタスク (`mix brain_case.factory.record_activity`)
  から呼ぶ。
  """

  alias BrainCase.Factory.Activity.GitHub

  @enforce_keys [:issues, :pull_requests, :issue_events, :comments, :review_comments, :reviews]
  defstruct @enforce_keys

  @type t :: %__MODULE__{
          issues: [GitHub.Issue.t()],
          pull_requests: [GitHub.PullRequest.t()],
          issue_events: [GitHub.IssueEvent.t()],
          comments: [GitHub.Comment.t()],
          review_comments: [GitHub.ReviewComment.t()],
          reviews: [GitHub.Review.t()]
        }
end
