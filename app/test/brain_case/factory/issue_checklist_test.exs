defmodule BrainCase.Factory.IssueChecklistTest do
  use ExUnit.Case, async: true

  alias BrainCase.Factory.IssueChecklist
  alias BrainCase.Factory.IssueChecklist.Event

  defp closed(body, state_reason \\ "completed"),
    do: %Event{action: "closed", state_reason: state_reason, body: body}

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

    test "コードブロックの見分け方は、画面に近づけてある (#205)" do
      # 引用の中のコードブロック、```` で開いたもの、後ろに文のある ``` の行
      assert IssueChecklist.unchecked("> ```\n> - [ ] 例\n> ```\n- [ ] 外") == [{nil, 1}]
      assert IssueChecklist.unchecked("````\n```\n- [ ] 例\n````\n- [ ] 外") == [{nil, 1}]
      assert IssueChecklist.unchecked("```\n```elixir\n- [ ] 例\n```\n- [ ] 外") == [{nil, 1}]
    end

    test "リストの中のコードブロックを深い字下げの印で閉じた後のチェックボックスも数える (画面で見える)" do
      assert IssueChecklist.unchecked("- [ ] A\n  ```\n  x\n    ```\n- [ ] B") == [{nil, 2}]
    end

    test "リストの印と同じ行で開くコードブロックなどの後も、画面で見えるチェックボックスを数え漏らさない" do
      for body <- [
            "- > ```\n  > x\n  > ```\n  > - [ ] y",
            "> - ```\n>   x\n>   ```\n> - [ ] y",
            "- ```\n  x\n  ```\n- [ ] y",
            "text\n\n    ```\n- [ ] y",
            "<!--\n```\n-->\n- [ ] y",
            "<pre>\n```\n</pre>\n\n- [ ] y",
            "<details>\n```\n\n- [ ] y",
            "- a\n  ```\n- [ ] y",
            "1. a\n   ```\n   code\n\n- [ ] y",
            "> - a\n>   ```\n> - [ ] y",
            "- <!--\n  ```\n  -->\n  - [ ] y",
            "- <div>\n  ```\n\n  - [ ] y",
            "- a\n    <!--\n  ```\n  -->\n  - [ ] y",
            "1. a\n      <!--\n   ```\n   -->\n   - [ ] y",
            "- a\n\t<div>\n  ```\n\n  - [ ] y",
            "- a\n  > ```\n  > x\n> - [ ] y",
            "- a\n\n  > ```\n\n> - [ ] y"
          ] do
        assert IssueChecklist.unchecked(body) == [{nil, 1}], body
      end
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
               {:incomplete, [{nil, 2}]}
    end

    test "完了で閉じた Issue のチェックボックスがすべて埋まっていれば complete を返す" do
      assert IssueChecklist.check(closed("- [x] a\n- [x] b")) == :complete
    end

    test "完了ではない理由 (見送り、重複) で閉じた Issue は見ない" do
      assert {:skipped, reason} = IssueChecklist.check(closed("- [ ] a", "not_planned"))
      assert reason =~ "not_planned"
      assert {:skipped, _} = IssueChecklist.check(closed("- [ ] a", "duplicate"))
    end

    test "閉じたとき以外のイベントは見ない" do
      event = %Event{action: "edited", state_reason: nil, body: "- [ ] a"}

      assert {:skipped, reason} = IssueChecklist.check(event)
      assert reason =~ "edited"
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
