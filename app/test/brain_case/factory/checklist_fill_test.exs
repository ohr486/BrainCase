defmodule BrainCase.Factory.ChecklistFillTest do
  use ExUnit.Case, async: true
  use ExUnitProperties

  alias BrainCase.Factory.ChecklistFill
  alias BrainCase.Factory.ChecklistFill.Issue
  alias BrainCase.Factory.ChecklistFill.PullRequest
  alias BrainCase.Factory.Test.Generators

  @issue """
  ### 終わりの条件

  - [ ] 一つ目の条件
  - [ ] 二つ目の条件
  - [ ] 三つ目の条件

  ### 完了の定義

  - [ ] ADR に当たる判断があれば、ADR を書いた
  """

  describe "fill/3" do
    test "PR の本文で埋めた項目と、文が同じ Issue のチェックボックスを埋める" do
      pr = "- [x] 一つ目の条件\n  - 根拠: テスト\n- [ ] 二つ目の条件"

      result = ChecklistFill.fill(@issue, pr, 70)

      assert result.body =~ "- [x] 一つ目の条件\n- [ ] 二つ目の条件\n- [ ] 三つ目の条件"
      assert result.filled == 1
      assert result.not_applicable == 0
      assert result.remaining == 3
    end

    test "「→」の後に根拠を続けた項目も、埋めたものとして扱う" do
      pr = "- [x] 一つ目の条件 → 満たした。テストで確かめた"

      result = ChecklistFill.fill(@issue, pr, 70)

      assert result.body =~ "- [x] 一つ目の条件\n"
      refute result.body =~ "満たした"
    end

    test "該当なしの項目は、理由を写さず、PR を指す言葉を足して埋める" do
      pr = "- [X] ADR に当たる判断があれば、ADR を書いた → 該当なし: 小さな変更で、ADR に当たらない"

      result = ChecklistFill.fill(@issue, pr, 70)

      assert result.body =~ "- [x] ADR に当たる判断があれば、ADR を書いた → 該当なし (PR #70 を参照)\n"
      refute result.body =~ "小さな変更"
      assert result.filled == 1
      assert result.not_applicable == 1
    end

    test "「該当なし」の後が区切りでなければ、該当なしではなく、埋めたものとして扱う" do
      pr = "- [x] 一つ目の条件 → 該当なしではない\n- [x] 二つ目の条件 → 該当なし"

      result = ChecklistFill.fill(@issue, pr, 70)

      assert result.body =~ "- [x] 一つ目の条件\n- [x] 二つ目の条件 → 該当なし (PR #70 を参照)\n"
      assert result.not_applicable == 1
    end

    test "すべて埋まれば、残りは 0 になる" do
      pr = """
      - [x] 一つ目の条件
      - [x] 二つ目の条件
      - [x] 三つ目の条件
      - [x] ADR に当たる判断があれば、ADR を書いた → 該当なし: なし
      """

      assert %{filled: 4, not_applicable: 1, remaining: 0} = ChecklistFill.fill(@issue, pr, 70)
    end

    test "文が少しでも違う項目と、「→」なしで文が続く項目は埋めない" do
      pr = "- [x] 一つ目の条件。\n- [x] 二つ目の条件を満たした\n- [x] 三つ目"

      result = ChecklistFill.fill(@issue, pr, 70)

      assert result.body == @issue
      assert result.filled == 0
    end

    test "PR の本文のコードブロックの中の項目は使わない" do
      pr = "```\n- [x] 一つ目の条件\n```"

      assert ChecklistFill.fill(@issue, pr, 70).filled == 0
    end

    test "すぐ下に要確認の行がある項目は使わない" do
      pr = """
      - [x] 一つ目の条件
        - 根拠: テスト
        - 要確認: テストを1つ消した
      - [x] 二つ目の条件
      - [x] 三つ目の条件 → 該当なし: 理由
        1. 要確認：理由が古い
      """

      result = ChecklistFill.fill(@issue, pr, 70)

      assert result.filled == 1
      assert result.body =~ "- [ ] 一つ目の条件\n- [x] 二つ目の条件\n- [ ] 三つ目の条件"
    end

    test "字下げのない行の後の要確認の行は、前の項目に効かない" do
      pr = "- [x] 一つ目の条件\n\n## 変更\n\n- foo\n  - 要確認: 別件"

      assert ChecklistFill.fill(@issue, pr, 70).filled == 1
    end

    test "引用の中の項目にも、要確認の行が効く" do
      pr = "> - [x] 一つ目の条件\n>   - 要確認: テストを消した\n> - [x] 二つ目の条件"

      result = ChecklistFill.fill(@issue, pr, 70)

      assert result.filled == 1
      assert result.body =~ "- [ ] 一つ目の条件\n- [x] 二つ目の条件"
    end

    test "根拠の続きの文 (字下げのない段落) の後の要確認の行も、前の項目に効く" do
      pr = "- [x] 一つ目の条件\n  - 根拠: 長い説明\n続きの文\n  - 要確認: 理由"

      assert ChecklistFill.fill(@issue, pr, 70).filled == 0
    end

    test "入れ子の項目の下の要確認の行は、その上の字下げのない項目も使わない印にする" do
      pr = "- [x] 一つ目の条件\n  - [x] 補足\n  - 要確認: テストを消した\n- [x] 二つ目の条件"

      result = ChecklistFill.fill(@issue, pr, 70)

      assert result.filled == 1
      assert result.body =~ "- [ ] 一つ目の条件\n- [x] 二つ目の条件"
    end

    test "要確認の書き方の揺れ (強調、コロンの前の空白、コロンなし) も拾う" do
      pr =
        "- [x] 一つ目の条件\n  - **要確認**: 理由\n- [x] 二つ目の条件\n  - 要確認 : 理由\n" <>
          "- [x] 三つ目の条件\n  - 要確認 - 理由"

      assert ChecklistFill.fill(@issue, pr, 70).filled == 0
    end

    test "要確認の行が付いた項目と同じ項目は、「→」の後が違う写しでも使わない" do
      pr = "- [x] 一つ目の条件 → 根拠\n  - 要確認: 理由\n- [x] 一つ目の条件 → 該当なし: 理由\n- [x] 一つ目の条件"

      assert ChecklistFill.fill(@issue, pr, 70).filled == 0
    end

    test "要確認の行が付いた項目と同じ文の項目が、ほかの場所にあっても使わない" do
      pr = "- [x] 一つ目の条件\n  - 要確認: 理由\n\n## 前の本文\n\n- [x] 一つ目の条件"

      assert ChecklistFill.fill(@issue, pr, 70).filled == 0
    end

    test "項目と要確認の行の間の空行は、項目の下の塊を終わらせない" do
      pr = "- [x] 一つ目の条件\n\n  - 要確認: 理由"

      assert ChecklistFill.fill(@issue, pr, 70).filled == 0
    end

    test "要確認の行は、すぐ上の埋めていない項目や、字下げのない行では使わない印にならない" do
      pr = "- [ ] 一つ目の条件\n  - 要確認: 理由\n- [x] 二つ目の条件\n- 要確認: 字下げなし"

      result = ChecklistFill.fill(@issue, pr, 70)

      assert result.filled == 1
      assert result.body =~ "- [x] 二つ目の条件"
    end

    test "PR の本文の HTML のコメントの中の項目は使わない" do
      pr = "<!--\n- [x] 一つ目の条件\n-->\n<!-- - [x] 二つ目の条件 -->"

      assert ChecklistFill.fill(@issue, pr, 70).filled == 0
    end

    test "PR の本文の閉じていない HTML のコメントは、本文の終わりまでをコメントとみなす" do
      pr = "- [x] 一つ目の条件\n<!--\n- [x] 二つ目の条件"

      assert ChecklistFill.fill(@issue, pr, 70).filled == 1
    end

    # 画面での見え方は、GitHub の Markdown の API で確かめた (#205)
    test "PR の本文の行の途中の `<!--` で、画面に見える要確認の行は効かせる (#205 の再現の手順)" do
      pr = "Issue: #1\n- [x] 一つ目の条件 → 根拠 <!--\n  - 要確認: テストを1つ消した\n-->"

      assert ChecklistFill.fill(@issue, pr, 70).filled == 0
    end

    test "PR の本文のインラインのコードの中の `<!--` で、下の要確認の行を消さない" do
      pr = "- [x] 一つ目の条件 → 根拠 `<!--` を数えない\n  - 要確認: x\n- [x] 二つ目の条件"

      result = ChecklistFill.fill(@issue, pr, 70)
      assert result.filled == 1
      assert result.body =~ "- [x] 二つ目の条件"
    end

    test "PR の本文の、画面でコードブロックの中にある項目は、`-->` の後でも使わない" do
      pr = "a `<!--` b\n```\n-->\n- [x] 一つ目の条件\n```"

      assert ChecklistFill.fill(@issue, pr, 70).filled == 0
    end

    test "PR の本文の `<!-->` は、そこで閉じたコメントとみなす" do
      assert ChecklistFill.fill(@issue, "<!-->\n- [x] 一つ目の条件\n-->", 70).filled == 1
    end

    test "PR の本文のコメントの塊の `-->` の後ろの項目は使わない (画面では、チェックボックスにならない)" do
      assert ChecklistFill.fill(@issue, "<!-- a --> - [x] 一つ目の条件", 70).filled == 0
    end

    test "PR の本文の、画面で見えるか分からない項目は使わないが、その下の要確認の行は効かせる" do
      pr = "text\n\n    - [x] 一つ目の条件\n      - 要確認: x\n\n- [x] 一つ目の条件\n- [x] 二つ目の条件"

      result = ChecklistFill.fill(@issue, pr, 70)
      assert result.filled == 1
      assert result.body =~ "- [ ] 一つ目の条件"
    end

    test "PR の本文のリストの中のコメントの塊が外に出たら、その後の項目は使わない (画面では隠れる)" do
      pr = "- [x] 一つ目の条件\n  <!--\n要確認: x\n-->\n- [x] 二つ目の条件"

      result = ChecklistFill.fill(@issue, pr, 70)
      assert result.filled == 1
      assert result.body =~ "- [x] 一つ目の条件"
      assert result.body =~ "- [ ] 二つ目の条件"
    end

    test "Issue の本文のコードブロックの中のチェックボックスは埋めない" do
      issue = "```\n- [ ] 一つ目の条件\n```\n- [ ] 一つ目の条件"

      result = ChecklistFill.fill(issue, "- [x] 一つ目の条件", 70)

      assert result.body == "```\n- [ ] 一つ目の条件\n```\n- [x] 一つ目の条件"
      assert result.remaining == 0
    end

    test "字下げ、番号付きのリスト、引用の形と、行の終わりの CR を保つ" do
      issue = "  * [ ] 一つ目の条件\r\n1. [ ] 二つ目の条件\r\n> - [ ] 三つ目の条件\r\n"
      pr = "- [x] 一つ目の条件\n- [x] 二つ目の条件\n- [x] 三つ目の条件"

      result = ChecklistFill.fill(issue, pr, 70)

      assert result.body == "  * [x] 一つ目の条件\r\n1. [x] 二つ目の条件\r\n> - [x] 三つ目の条件\r\n"
    end

    test "Issue で埋めてある項目は、そのままにする" do
      issue = "- [x] 一つ目の条件 → 人が埋めた"

      result = ChecklistFill.fill(issue, "- [x] 一つ目の条件", 70)

      assert result.body == issue
      assert result.filled == 0
    end

    test "文のない空のチェックボックスは埋めない" do
      assert ChecklistFill.fill("- [ ]", "- [x] ", 70).filled == 0
    end

    test "本文が null なら、空の本文として扱う" do
      assert %{body: "", filled: 0, remaining: 0} = ChecklistFill.fill(nil, nil, 70)
    end
  end

  describe "run/2" do
    defp pull_request(merged),
      do: %PullRequest{number: 70, merged: merged, body: "- [x] 一つ目の条件"}

    test "マージされた PR の本文で、Issue のチェックボックスを埋める" do
      assert {:filled, result} =
               ChecklistFill.run(pull_request(true), %Issue{body: "- [ ] 一つ目の条件"})

      assert result.body == "- [x] 一つ目の条件"
      assert result.pr == 70
    end

    test "マージされずに閉じた PR では埋めない" do
      assert {:skipped, reason} =
               ChecklistFill.run(pull_request(false), %Issue{body: "- [ ] 一つ目の条件"})

      assert reason =~ "マージされていない"
    end

    test "つないだ番号が PR のものなら埋めない (PR の本文を書き換えず、PR を閉じない)" do
      assert {:skipped, reason} =
               ChecklistFill.run(pull_request(true), %Issue{
                 body: "- [ ] 一つ目の条件",
                 pull_request: true
               })

      assert reason =~ "PR のもの"
    end
  end

  describe "comment/1" do
    test "埋めた数と残りの数を書き、残りがあれば埋めて閉じるよう頼む" do
      text =
        ChecklistFill.comment(%{pr: 70, filled: 3, not_applicable: 1, remaining: 2, body: ""})

      assert String.starts_with?(text, ChecklistFill.marker())
      assert text =~ "PR #70"
      assert text =~ "埋めた項目: 3 (うち該当なし: 1)"
      assert text =~ "残りの項目: 2"
      assert text =~ "完了で閉じてください"
    end

    test "残りがなければ、完了で閉じたことを書く" do
      text =
        ChecklistFill.comment(%{pr: 70, filled: 3, not_applicable: 0, remaining: 0, body: ""})

      assert text =~ "残りの項目: 0"
      assert text =~ "完了で閉じました"
    end
  end

  describe "性質 (プロパティベーステスト)" do
    property "埋めるのは、2回やっても1回と同じで、行の数を変えない" do
      check all issue_lines <- list_of(Generators.body_line()),
                pr_lines <- list_of(Generators.body_line()),
                max_run_time: Generators.max_run_time() do
        issue_body = Enum.join(issue_lines, "\n")
        pr_body = Enum.join(pr_lines, "\n")

        once = ChecklistFill.fill(issue_body, pr_body, 1)
        twice = ChecklistFill.fill(once.body, pr_body, 1)

        assert twice.body == once.body
        assert twice.filled == 0
        assert twice.not_applicable == 0
        assert length(String.split(once.body, "\n")) == length(String.split(issue_body, "\n"))
      end
    end
  end
end
