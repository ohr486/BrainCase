defmodule BrainCase.IssueChecklistTest do
  use ExUnit.Case, async: true

  alias BrainCase.IssueChecklist

  defp event_json(action, issue), do: JSON.encode!(%{"action" => action, "issue" => issue})

  defp closed(body, state_reason \\ "completed"),
    do: event_json("closed", %{"number" => 39, "body" => body, "state_reason" => state_reason})

  describe "unchecked_lines/1" do
    test "埋めていないチェックボックスの行の番号を返す" do
      body = "### 終わりの条件\n\n- [x] 済んだ\n- [ ] まだ\n* [ ] これもまだ\n  - [ ] 字下げしたもの"

      assert IssueChecklist.unchecked_lines(body) == [4, 5, 6]
    end

    test "大文字の X も、埋めたものとして扱う" do
      assert IssueChecklist.unchecked_lines("- [X] 済んだ\n- [x] 済んだ") == []
    end

    test "コードブロックの中のチェックボックスは数えない" do
      body = "- [x] 済んだ\n```markdown\n- [ ] 例\n```\n~~~\n- [ ] 例\n~~~"

      assert IssueChecklist.unchecked_lines(body) == []
    end

    test "本文が空か null なら、空のリストを返す" do
      assert IssueChecklist.unchecked_lines("") == []
      assert IssueChecklist.unchecked_lines(nil) == []
    end

    test "行の途中の [ ] は、チェックボックスとして数えない" do
      assert IssueChecklist.unchecked_lines("配列は [ ] と書く\n-[ ] 空白がない") == []
    end
  end

  describe "check/1" do
    test "完了で閉じた Issue に、埋めていないチェックボックスがあれば incomplete を返す" do
      assert IssueChecklist.check(closed("- [x] a\n- [ ] b\n- [ ] c")) ==
               {:ok, {:incomplete, [2, 3]}}
    end

    test "完了で閉じた Issue のチェックボックスがすべて埋まっていれば complete を返す" do
      assert IssueChecklist.check(closed("- [x] a\n- [x] b")) == {:ok, :complete}
    end

    test "完了ではない理由 (見送り、重複) で閉じた Issue は見ない" do
      assert {:ok, {:skipped, reason}} = IssueChecklist.check(closed("- [ ] a", "not_planned"))
      assert reason =~ "not_planned"
      assert {:ok, {:skipped, _}} = IssueChecklist.check(closed("- [ ] a", "duplicate"))
    end

    test "閉じたとき以外のイベントは見ない" do
      json = event_json("edited", %{"body" => "- [ ] a", "state_reason" => nil})

      assert {:ok, {:skipped, reason}} = IssueChecklist.check(json)
      assert reason =~ "edited"
    end

    test "JSON として読めなければ、エラーにする" do
      assert {:error, message} = IssueChecklist.check("{")
      assert message =~ "JSON"
    end

    test "JSON のオブジェクトでなければ、エラーにする" do
      assert {:error, message} = IssueChecklist.check("[]")
      assert message =~ "オブジェクト"
    end

    test "issue がないイベントは、エラーにする" do
      assert {:error, message} = IssueChecklist.check(JSON.encode!(%{"action" => "closed"}))
      assert message =~ "issue"
    end

    test "本文が文字列でも null でもなければ、エラーにする" do
      json = event_json("closed", %{"body" => 1, "state_reason" => "completed"})

      assert {:error, message} = IssueChecklist.check(json)
      assert message =~ "body"
    end
  end

  describe "comment/1" do
    test "埋めていない行の番号を書き、本文は写さない" do
      comment = IssueChecklist.comment({:incomplete, [14, 22]})

      assert String.starts_with?(comment, IssueChecklist.marker())
      assert comment =~ "14 行目"
      assert comment =~ "22 行目"
      assert comment =~ "needs:checklist"
    end

    test "すべて埋まったときの文面を作る" do
      comment = IssueChecklist.comment(:complete)

      assert String.starts_with?(comment, IssueChecklist.marker())
      assert comment =~ "すべて埋まりました"
    end
  end
end
