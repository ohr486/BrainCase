defmodule BrainCase.Factory.IssueCheck.TemplateTest do
  use ExUnit.Case, async: true

  alias BrainCase.Factory.IssueCheck.Template
  alias BrainCase.Factory.Test.IssueTemplates

  describe "from_map/2" do
    test "必須の欄の見出しだけを、フォームの順に取り出す" do
      yaml = %{
        "name" => "作業",
        "labels" => ["type:task"],
        "body" => [
          %{"type" => "markdown", "attributes" => %{"value" => "説明"}},
          %{
            "type" => "textarea",
            "attributes" => %{"label" => "目的"},
            "validations" => %{"required" => true}
          },
          %{"type" => "textarea", "attributes" => %{"label" => "関係する文書"}},
          %{
            "type" => "dropdown",
            "attributes" => %{"label" => "高リスクに当たるか"},
            "validations" => %{"required" => true}
          },
          %{
            "type" => "input",
            "attributes" => %{"label" => "版"},
            "validations" => %{"required" => false}
          }
        ]
      }

      assert {:ok, template} = Template.from_map(yaml, "task.yml")
      assert template.file == "task.yml"
      assert template.labels == ["type:task"]
      assert template.required == ["目的", "高リスクに当たるか"]
      assert template.headings == ["目的", "関係する文書", "高リスクに当たるか", "版"]
    end

    test "labels か body がないテンプレートは、エラーにする" do
      assert {:error, message} = Template.from_map(%{"name" => "x"}, "x.yml")
      assert message =~ "x.yml"
    end

    test "文字列でないラベルがあるテンプレートは、エラーにする" do
      assert {:error, message} = Template.from_map(%{"labels" => [1], "body" => []}, "x.yml")
      assert message =~ "x.yml"
    end

    test "見出しのない欄があるテンプレートは、エラーにする" do
      yaml = %{
        "labels" => ["type:task"],
        "body" => [%{"type" => "textarea", "attributes" => %{}}]
      }

      assert {:error, message} = Template.from_map(yaml, "x.yml")
      assert message =~ "x.yml"
    end
  end

  describe "load_dir/1" do
    test "リポジトリの Issue テンプレート (.github/ISSUE_TEMPLATE) を、config.yml を除いてすべて読む" do
      assert {:ok, templates} = Template.load_dir(IssueTemplates.dir())

      assert templates |> Enum.map(& &1.file) |> Enum.sort() ==
               ["bug.yml", "feature.yml", "hypothesis.yml", "task.yml"]

      task = Enum.find(templates, &(&1.file == "task.yml"))
      assert task.labels == ["type:task"]
      assert task.required == ["目的", "終わりの条件", "完了の定義", "高リスクに当たるか"]
    end

    test "ないディレクトリは、エラーにする" do
      assert {:error, message} = Template.load_dir("/nonexistent/issue-templates")
      assert message =~ "/nonexistent/issue-templates"
    end

    @tag :tmp_dir
    test "YAML として読めないファイルは、エラーにする", %{tmp_dir: dir} do
      File.write!(Path.join(dir, "broken.yml"), "labels: [type:task\n")

      assert {:error, message} = Template.load_dir(dir)
      assert message =~ "broken.yml"
    end

    @tag :tmp_dir
    test "テンプレートが1つもないディレクトリは、エラーにする", %{tmp_dir: dir} do
      File.write!(Path.join(dir, "config.yml"), "blank_issues_enabled: false\n")

      assert {:error, message} = Template.load_dir(dir)
      assert message =~ dir
    end
  end
end
