defmodule BrainCase.Factory.ChecklistFillTest do
  use ExUnit.Case, async: true

  alias BrainCase.Factory.ChecklistFill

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
    defp event(pull_request),
      do: JSON.encode!(%{"action" => "closed", "pull_request" => pull_request})

    defp issue(body), do: JSON.encode!(%{"number" => 54, "body" => body})

    test "マージされた PR の本文で、Issue のチェックボックスを埋める" do
      json = event(%{"number" => 70, "merged" => true, "body" => "- [x] 一つ目の条件"})

      assert {:ok, {:filled, result}} = ChecklistFill.run(json, issue("- [ ] 一つ目の条件"))
      assert result.body == "- [x] 一つ目の条件"
      assert result.pr == 70
    end

    test "マージされずに閉じた PR では埋めない" do
      json = event(%{"number" => 70, "merged" => false, "body" => "- [x] 一つ目の条件"})

      assert {:ok, {:skipped, reason}} = ChecklistFill.run(json, issue("- [ ] 一つ目の条件"))
      assert reason =~ "マージされていない"
    end

    test "PR のイベントが読めなければ、エラーにする" do
      assert {:error, message} = ChecklistFill.run("{", issue(""))
      assert message =~ "JSON"
      assert {:error, message} = ChecklistFill.run("[]", issue(""))
      assert message =~ "オブジェクト"
      assert {:error, message} = ChecklistFill.run(JSON.encode!(%{}), issue(""))
      assert message =~ "pull_request"
    end

    test "PR の番号か本文の形が違えば、エラーにする" do
      bad_number = event(%{"number" => "70", "merged" => true, "body" => ""})
      bad_body = event(%{"number" => 70, "merged" => true, "body" => 1})

      assert {:error, message} = ChecklistFill.run(bad_number, issue(""))
      assert message =~ "number"
      assert {:error, message} = ChecklistFill.run(bad_body, issue(""))
      assert message =~ "body"
    end

    test "Issue が読めないか、本文の形が違えば、エラーにする" do
      json = event(%{"number" => 70, "merged" => true, "body" => nil})

      assert {:error, message} = ChecklistFill.run(json, "{")
      assert message =~ "JSON"
      assert {:error, message} = ChecklistFill.run(json, JSON.encode!(%{"body" => 1}))
      assert message =~ "body"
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
end
