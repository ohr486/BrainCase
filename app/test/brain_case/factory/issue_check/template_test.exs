defmodule BrainCase.Factory.IssueCheck.TemplateTest do
  use ExUnit.Case, async: true

  alias BrainCase.Factory.IssueCheck.Template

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

    test "種類 (type) のない欄は、見出しとして扱わない" do
      yaml = %{
        "labels" => ["type:task"],
        "body" => [
          %{"attributes" => %{"label" => "種類のない欄"}},
          %{"type" => "textarea", "attributes" => %{"label" => "目的"}}
        ]
      }

      assert {:ok, %Template{headings: ["目的"], required: []}} = Template.from_map(yaml, "x.yml")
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
end
