defmodule BrainCase.Factory.IssueCheckTest do
  use ExUnit.Case, async: true

  alias BrainCase.Factory.IssueCheck
  alias BrainCase.Factory.IssueCheck.Issue
  alias BrainCase.Factory.IssueCheck.Template
  alias BrainCase.Factory.IssueCheck.TemplateDir
  alias BrainCase.Factory.Test.IssueTemplates

  @after_cutoff ~U[2026-12-29 00:00:00Z]

  setup_all do
    {:ok, templates} = TemplateDir.load(IssueTemplates.dir())
    %{templates: templates}
  end

  defp issue(body, labels \\ ["type:task"], created_at \\ @after_cutoff) do
    %Issue{body: body, labels: labels, created_at: created_at}
  end

  # 作業のテンプレートの本文を作る。overrides で欄の中身を変え、nil にするとその欄 (見出しごと) を消す
  defp task_body(overrides \\ %{}) do
    sections =
      Map.merge(
        %{
          "目的" => "テンプレートの欠けを見つける",
          "終わりの条件" => "- [ ] 欠けた Issue にラベルが付く",
          "完了の定義" => "- [ ] 終わりの条件をすべて満たした",
          "担い手" => "工場 (worker:factory)",
          "高リスクに当たるか" => "当たらない",
          "関係する文書" => "_No response_"
        },
        overrides
      )

    ["目的", "終わりの条件", "完了の定義", "担い手", "高リスクに当たるか", "関係する文書"]
    |> Enum.reject(&is_nil(sections[&1]))
    |> Enum.map_join("\n\n", &"### #{&1}\n\n#{sections[&1]}")
  end

  describe "check/2 で見ない Issue" do
    test "テンプレートを入れた #16 より前に作られた Issue は、見ない", %{templates: templates} do
      old = issue("", [], ~U[2026-12-27 17:14:36Z])

      assert {:skipped, reason} = IssueCheck.check(old, templates)
      assert reason =~ "2026-12-27T17:14:37Z"
    end

    test "#16 が入った時刻ちょうどに作られた Issue は、見る", %{templates: templates} do
      at_cutoff = issue(task_body(), ["type:task"], ~U[2026-12-27 17:14:37Z])

      assert {:complete, %Template{file: "task.yml"}} = IssueCheck.check(at_cutoff, templates)
    end
  end

  describe "check/2 でそろっている Issue" do
    test "必須の欄がすべて埋まっていれば、そろっている", %{templates: templates} do
      assert {:complete, %Template{file: "task.yml"}} =
               IssueCheck.check(issue(task_body()), templates)
    end

    test "任意の欄 (関係する文書) は、なくても空でもよい", %{templates: templates} do
      body = task_body(%{"関係する文書" => nil})

      assert {:complete, _} = IssueCheck.check(issue(body), templates)
    end

    test "改行が CRLF でも読める", %{templates: templates} do
      body = String.replace(task_body(), "\n", "\r\n")

      assert {:complete, _} = IssueCheck.check(issue(body), templates)
    end

    test "テンプレートにない ### の小見出しは、欄の中身として扱う", %{templates: templates} do
      body = task_body(%{"目的" => "### 小見出し\n\n説明"})

      assert {:complete, _} = IssueCheck.check(issue(body), templates)
    end

    test "種類のラベルのほかにラベルがあってもよい", %{templates: templates} do
      assert {:complete, _} =
               IssueCheck.check(issue(task_body(), ["type:task", "factory:ready"]), templates)
    end

    test "週に1回の audit が落ちたときに作る Issue の本文は、作業のテンプレートとそろっている",
         %{templates: templates} do
      body = IssueTemplates.audit_failure_issue_body()

      assert {:complete, %Template{file: "task.yml"}} = IssueCheck.check(issue(body), templates)
    end
  end

  describe "check/2 で欠けている Issue" do
    test "種類のラベルがなければ、どのテンプレートかが分からないと返す", %{templates: templates} do
      assert {:incomplete, nil, [{:no_template_label, labels}]} =
               IssueCheck.check(issue(task_body(), ["bug"]), templates)

      assert labels == ["type:bug", "type:feature", "type:hypothesis", "type:task"]
    end

    test "種類のラベルが2つ以上あれば、どのテンプレートかが分からないと返す", %{templates: templates} do
      assert {:incomplete, nil, [{:many_template_labels, ["type:bug", "type:task"]}]} =
               IssueCheck.check(issue(task_body(), ["type:task", "type:bug"]), templates)
    end

    test "必須の欄の見出しがなければ、その見出しを返す", %{templates: templates} do
      body = task_body(%{"終わりの条件" => nil, "高リスクに当たるか" => nil})

      assert {:incomplete, %Template{file: "task.yml"},
              [{:missing, "終わりの条件"}, {:missing, "高リスクに当たるか"}]} =
               IssueCheck.check(issue(body), templates)
    end

    test "本文がない (nil) Issue は、必須の見出しがすべて欠けている", %{templates: templates} do
      assert {:incomplete, %Template{file: "task.yml"}, problems} =
               IssueCheck.check(issue(nil), templates)

      assert problems == [
               {:missing, "目的"},
               {:missing, "終わりの条件"},
               {:missing, "完了の定義"},
               {:missing, "担い手"},
               {:missing, "高リスクに当たるか"}
             ]
    end

    test "空の欄、_No response_、中身のないチェックボックスだけの欄は、空として返す",
         %{templates: templates} do
      body =
        task_body(%{
          "目的" => "   ",
          "終わりの条件" => "- [ ] \n- [ ]",
          "高リスクに当たるか" => "_No response_"
        })

      assert {:incomplete, %Template{file: "task.yml"}, problems} =
               IssueCheck.check(issue(body), templates)

      assert problems == [
               {:empty, "目的"},
               {:empty, "終わりの条件"},
               {:empty, "高リスクに当たるか"}
             ]
    end

    test "同じ見出しが2つあれば、最初のものを見る", %{templates: templates} do
      body = task_body(%{"目的" => ""}) <> "\n\n### 目的\n\n後ろに書いた目的"

      assert {:incomplete, %Template{file: "task.yml"}, [{:empty, "目的"}]} =
               IssueCheck.check(issue(body), templates)
    end
  end
end
