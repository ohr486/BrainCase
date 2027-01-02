defmodule BrainCase.Factory.LinkedIssue do
  @moduledoc """
  PR が閉じたときに、PR とつなぐ Issue (工場のラベルを付け替え、チェックボックスを埋める Issue) を決める (#203)。

  `.github/workflows/factory-merged.yml` のシェルにあった判断を移した (工場の判断の ADR)。
  GitHub への通信と、どの PR を対象にするか (作った人が書き込み権限のある人か、同じリポジトリのブランチか) は、
  ワークフロー (ジョブの if) が受け持つ。ここは、イベントの中身から番号を決めるだけである。

  - 工場の PR (作ったのが工場の App): ブランチの名前 (`claude/issue-<番号>-...`) から読む。本文からは読まない
    (本文はエージェントが書くため)。この名前は、工場の Claude Code の Action が、起動した Issue の番号から作る
  - 人の PR: 本文の、行の全体が `Issue: #<番号>` の行 (CLAUDE.md の決まり) から読む。1つのときだけ使い、
    ないときと2つ以上あるときは使わない (どの Issue か決められないため)。HTML のコメントとコードブロックの中の行は
    数えない (人がマージの前に画面で読むのと同じ見え方にする。`BrainCase.Factory.MarkdownText`)。画面で見えるか
    分からない行は、数えるが、つなぐのには使わない (その行だけなら、つながない。ほかに行があれば、2つ以上として扱う)

  利用状況 (`BrainCase.Factory.Activity.GitHub.PullRequest`) は、同じ形の行の最初の1つを読み、コメントとコードブロックの
  中も数え、0 と頭に 0 の付く番号も読む (ここは使わない。GitHub の番号は 1 から始まり、頭に 0 は付かない)。
  そろえない: 利用状況は、出来事を作業に数え分けるための目安で、外れても数がずれるだけだが、
  ここは Issue の本文を書き換えて閉じるので、決められないときは何もしない側に倒す。

  公開の API (ソフトウェアアーキテクチャの ADR の決まり3): 工場の機能 (`BrainCase.Factory`) の外にある、
  工場の Mix のタスク (`mix brain_case.factory.link_issue`) から呼ぶ。
  """

  alias BrainCase.Factory.LinkedIssue.PullRequest
  alias BrainCase.Factory.MarkdownText

  # 工場の App のアカウント (PR の user.login)
  @factory_app "braincase-factory[bot]"
  @factory_branch ~r/^claude\/issue-([1-9]\d*)-/
  @issue_line ~r/^Issue: #([1-9]\d*)\s*$/

  @typedoc """
  決めた結果。factory は工場の PR か (ラベルを付け替えるのは工場の PR だけ)。
  決められなければ number は nil で、reason に理由を書く
  """
  @type result :: %{
          factory: boolean(),
          number: pos_integer() | nil,
          reason: String.t() | nil
        }

  @doc """
  PR とつなぐ Issue を決める。

      iex> alias BrainCase.Factory.LinkedIssue
      iex> pr = %LinkedIssue.PullRequest{author: "someone", head_ref: "feat/1-x", body: "Issue: #12\\n"}
      iex> LinkedIssue.find(pr)
      %{factory: false, number: 12, reason: nil}
  """
  @spec find(PullRequest.t()) :: result()
  def find(%PullRequest{author: @factory_app, head_ref: head_ref}) do
    case Regex.run(@factory_branch, head_ref, capture: :all_but_first) do
      [number] ->
        found(true, number)

      nil ->
        none(
          true,
          "工場の PR のブランチの名前 (#{head_ref}) が claude/issue-<番号>- の形ではない (つないだ Issue が分からない)"
        )
    end
  end

  def find(%PullRequest{body: body}) do
    lines =
      for {visibility, line} <- MarkdownText.lines(body || ""),
          number = issue_line(line),
          do: {visibility, number}

    case lines do
      [{:visible, number}] ->
        found(false, number)

      [{:uncertain, _number}] ->
        none(false, "PR の本文の `Issue: #<番号>` の行が、見え方が簡単に決まらない書き方 (コメントやコードの近く、HTML など) の後にある")

      [] ->
        none(false, "PR の本文に `Issue: #<番号>` の行がない")

      many ->
        none(false, "PR の本文に `Issue: #<番号>` の行が #{length(many)} 個ある (1つのときだけ使う)")
    end
  end

  defp issue_line(line) do
    case Regex.run(@issue_line, String.trim_trailing(line, "\r"), capture: :all_but_first) do
      [number] -> number
      nil -> nil
    end
  end

  defp found(factory, number),
    do: %{factory: factory, number: String.to_integer(number), reason: nil}

  defp none(factory, reason), do: %{factory: factory, number: nil, reason: reason}
end
