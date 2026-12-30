defmodule BrainCase.Factory.IssueChecklistTest do
  use ExUnit.Case, async: true

  alias BrainCase.Factory.IssueChecklist

  defp event_json(action, issue), do: JSON.encode!(%{"action" => action, "issue" => issue})

  defp closed(body, state_reason \\ "completed"),
    do: event_json("closed", %{"number" => 39, "body" => body, "state_reason" => state_reason})

  describe "unchecked/1" do
    test "見出しごとに、埋めていないチェックボックスの数を返す" do
      body =
        "### 終わりの条件\n\n- [x] 済んだ\n- [ ] まだ\n* [ ] これもまだ\n\n### 完了の定義\n\n  - [ ] 字下げしたもの"

      assert IssueChecklist.unchecked(body) == [{"終わりの条件", 2}, {"完了の定義", 1}]
    end

    test "見出しの前のチェックボックスは、見出しなし (nil) として数える" do
      assert IssueChecklist.unchecked("- [ ] a\n### 目的\n- [ ] b") == [{nil, 1}, {"目的", 1}]
    end

    test "大文字の X も、埋めたものとして扱う" do
      assert IssueChecklist.unchecked("- [X] 済んだ\n- [x] 済んだ") == []
    end

    test "番号付きのリストと、引用の中のチェックボックスも数える" do
      body = "### 手順\n1. [ ] 一つ目\n2) [ ] 二つ目\n> - [ ] 引用\n> > * [ ] 二重の引用"

      assert IssueChecklist.unchecked(body) == [{"手順", 4}]
    end

    test "コードブロックの中のチェックボックスと見出しは数えない" do
      body = "### a\n```markdown\n### b\n- [ ] 例\n```\n~~~\n- [ ] 例\n~~~\n- [ ] 外"

      assert IssueChecklist.unchecked(body) == [{"a", 1}]
    end

    test "開いたときと違う印の行では、コードブロックを閉じない" do
      body = "```\n~~~\n- [ ] まだコードの中\n```\n- [ ] 外"

      assert IssueChecklist.unchecked(body) == [{nil, 1}]
    end

    test "本文が空か null なら、空のリストを返す" do
      assert IssueChecklist.unchecked("") == []
      assert IssueChecklist.unchecked(nil) == []
    end

    test "行の途中の [ ] は、チェックボックスとして数えない" do
      assert IssueChecklist.unchecked("配列は [ ] と書く\n-[ ] 空白がない") == []
    end
  end

  describe "check/1" do
    test "完了で閉じた Issue に、埋めていないチェックボックスがあれば incomplete を返す" do
      assert IssueChecklist.check(closed("- [x] a\n- [ ] b\n- [ ] c")) ==
               {:ok, {:incomplete, [{nil, 2}]}}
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
    test "見出しをコードの書式で囲んで、埋めていない数を書く" do
      comment = IssueChecklist.comment({:incomplete, [{"終わりの条件", 2}, {nil, 1}]})

      assert String.starts_with?(comment, IssueChecklist.marker())
      assert comment =~ "`終わりの条件` に 2 つ"
      assert comment =~ "見出しの前に 1 つ"
      assert comment =~ "needs:checklist"
    end

    test "見出しのバッククォートを外し、長い見出しは切る" do
      heading = "`@someone` " <> String.duplicate("あ", 100)
      comment = IssueChecklist.comment({:incomplete, [{heading, 1}]})

      # 見出しは 30 文字まで (「@someone 」の 9 文字と「あ」20 文字と「…」)
      assert comment =~ "`@someone " <> String.duplicate("あ", 20) <> "…` に 1 つ"
      refute comment =~ String.duplicate("あ", 21)
    end

    test "すべて埋まったときの文面を作る" do
      comment = IssueChecklist.comment(:complete)

      assert String.starts_with?(comment, IssueChecklist.marker())
      assert comment =~ "すべて埋まりました"
    end
  end
end
