defmodule BrainCase.Factory.IssueCheck.TemplateDirTest do
  use ExUnit.Case, async: true

  alias BrainCase.Factory.IssueCheck.TemplateDir
  alias BrainCase.Factory.Test.IssueTemplates

  describe "load/1" do
    test "リポジトリの Issue テンプレート (.github/ISSUE_TEMPLATE) を、config.yml を除いてすべて読む" do
      assert {:ok, templates} = TemplateDir.load(IssueTemplates.dir())

      assert templates |> Enum.map(& &1.file) |> Enum.sort() ==
               ["bug.yml", "feature.yml", "hypothesis.yml", "task.yml"]

      task = Enum.find(templates, &(&1.file == "task.yml"))
      assert task.labels == ["type:task"]
      assert task.required == ["目的", "終わりの条件", "完了の定義", "作業者", "高リスクに当たるか"]
    end

    test "ないディレクトリは、エラーにする" do
      assert {:error, message} = TemplateDir.load("/nonexistent/issue-templates")
      assert message =~ "/nonexistent/issue-templates"
    end

    @tag :tmp_dir
    test "YAML として読めないファイルは、エラーにする", %{tmp_dir: dir} do
      File.write!(Path.join(dir, "broken.yml"), "labels: [type:task\n")

      assert {:error, message} = TemplateDir.load(dir)
      assert message =~ "broken.yml"
    end

    @tag :tmp_dir
    test "テンプレートが1つもないディレクトリは、エラーにする", %{tmp_dir: dir} do
      File.write!(Path.join(dir, "config.yml"), "blank_issues_enabled: false\n")

      assert {:error, message} = TemplateDir.load(dir)
      assert message =~ dir
    end
  end
end
