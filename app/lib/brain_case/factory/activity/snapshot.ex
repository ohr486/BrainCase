defmodule BrainCase.Factory.Activity.Snapshot do
  @moduledoc """
  利用状況の行を決める (`BrainCase.Factory.Activity.rows/3`) ための入力。取り込みの1回ぶんに、GitHub の API から集めた
  データの写しである。どれも GitHub の API の JSON から作った構造体 (`BrainCase.Factory.Activity.GitHub.*`)。
  作業者のラベルとレビューの状態は、この写しを撮った (取り込む) ときの値になる (templates/brain/README.md の「利用状況」)。

  名前は `Snapshot` にする。`Sources` はソースコードと、`Repository` はリポジトリそのものや、データの読み書きを隠す型と
  読めるため。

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
