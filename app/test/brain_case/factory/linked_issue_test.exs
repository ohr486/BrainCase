defmodule BrainCase.Factory.LinkedIssueTest do
  use ExUnit.Case, async: true

  alias BrainCase.Factory.LinkedIssue
  alias BrainCase.Factory.LinkedIssue.PullRequest

  doctest LinkedIssue

  defp factory(head_ref, body \\ "Issue: #9"),
    do: %PullRequest{author: "braincase-factory[bot]", head_ref: head_ref, body: body}

  defp human(body), do: %PullRequest{author: "someone", head_ref: "feat/5-x", body: body}

  describe "工場の PR" do
    test "ブランチの名前から読み、本文は読まない" do
      assert LinkedIssue.find(factory("claude/issue-54-20270101-0000")) ==
               %{factory: true, number: 54, reason: nil}
    end

    test "ブランチの名前が決まった形でなければ、決めない (本文に行があっても)" do
      for ref <- ["feat/54-x", "claude/issue-abc-1", "claude/issue-054-1", "xclaude/issue-54-1"] do
        assert %{factory: true, number: nil, reason: reason} = LinkedIssue.find(factory(ref))
        assert reason =~ "ブランチの名前 (#{ref})"
      end
    end
  end

  describe "人の PR" do
    test "本文の、行の全体が `Issue: #<番号>` の行が1つなら、その番号にする" do
      assert LinkedIssue.find(human("説明\n\nIssue: #201\n\n## 変えたこと")) ==
               %{factory: false, number: 201, reason: nil}
    end

    test "行の終わりの空白と CR は許す" do
      assert %{number: 201} = LinkedIssue.find(human("a\r\nIssue: #201  \r\nb\r\n"))
    end

    test "行がなければ決めない。文の途中や、形の違う行は数えない" do
      for body <- [
            nil,
            "",
            "Issue #201",
            "関係: Issue: #201",
            " Issue: #201",
            "Issue: #201 ほか",
            "Issue: #0"
          ] do
        assert %{factory: false, number: nil, reason: reason} = LinkedIssue.find(human(body))
        assert reason =~ "行がない"
      end
    end

    test "行が2つ以上あれば、同じ番号でも決めない" do
      for body <- ["Issue: #1\nIssue: #2", "Issue: #1\nIssue: #1"] do
        assert %{number: nil, reason: reason} = LinkedIssue.find(human(body))
        assert reason =~ "2 個"
      end
    end

    test "コードブロックと HTML のコメントの中の行は数えない" do
      body = "Issue: #201\n```\nIssue: #5\n```\n<!-- Issue: #6 -->\n<!--\nIssue: #7\n-->"
      assert %{number: 201} = LinkedIssue.find(human(body))

      assert %{number: nil} = LinkedIssue.find(human("```\nIssue: #5\n```"))
      assert %{number: nil} = LinkedIssue.find(human("<!--\nIssue: #6\n-->"))
    end

    test "インラインのコードの中の `<!--` で、2つ目の行を消さない" do
      assert %{number: nil, reason: reason} =
               LinkedIssue.find(human("Issue: #1\n`<!--` を書く例\nIssue: #2"))

      assert reason =~ "2 個"
    end

    test "画面で見えるか分からない行は、数えるが、つなぐのには使わない" do
      assert %{number: nil, reason: reason} = LinkedIssue.find(human("<details>\nIssue: #5"))
      assert reason =~ "見え方が簡単に決まらない"

      assert %{number: nil, reason: reason} =
               LinkedIssue.find(human("Issue: #5\n<details>\nIssue: #6"))

      assert reason =~ "2 個"
    end

    test "工場の App でなければ、claude/issue- のブランチでも本文から読む" do
      pr = %PullRequest{author: "someone", head_ref: "claude/issue-54-x", body: "Issue: #7"}
      assert LinkedIssue.find(pr) == %{factory: false, number: 7, reason: nil}
    end
  end
end
