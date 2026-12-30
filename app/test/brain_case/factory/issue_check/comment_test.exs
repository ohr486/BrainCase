defmodule BrainCase.Factory.IssueCheck.CommentTest do
  use ExUnit.Case, async: true

  alias BrainCase.Factory.IssueCheck.Comment
  alias BrainCase.Factory.IssueCheck.Template

  @task %Template{file: "task.yml", labels: ["type:task"], required: [], headings: []}

  test "欠けているときは、印と、テンプレートと、欠けた欄をすべて書く" do
    comment = Comment.render({:incomplete, @task, [{:missing, "終わりの条件"}, {:empty, "目的"}]})

    assert String.starts_with?(comment, Comment.marker())
    assert comment =~ "`.github/ISSUE_TEMPLATE/task.yml`"
    assert comment =~ "- 「終わりの条件」の見出しがない"
    assert comment =~ "- 「目的」が空"
    assert comment =~ "templates/issue/README.md"
  end

  test "種類のラベルがないときは、選べるラベルを書く" do
    comment =
      Comment.render({:incomplete, nil, [{:no_template_label, ["type:bug", "type:task"]}]})

    assert comment =~ "`type:bug`、`type:task`"
    assert comment =~ "フォーム"
    assert comment =~ "メンテナー"
    refute comment =~ ".github/ISSUE_TEMPLATE/"
  end

  test "種類のラベルが2つ以上あるときは、そのラベルを書く" do
    comment =
      Comment.render({:incomplete, nil, [{:many_template_labels, ["type:bug", "type:task"]}]})

    assert comment =~ "`type:bug`、`type:task`"
  end

  test "そろったときは、印と、そろったことを書く" do
    comment = Comment.render({:complete, @task})

    assert String.starts_with?(comment, Comment.marker())
    assert comment =~ "そろいました"
    assert comment =~ "`.github/ISSUE_TEMPLATE/task.yml`"
  end

  test "印は、HTML のコメント (画面には出ない) にする" do
    assert Comment.marker() =~ ~r/\A<!-- .+ -->\z/
  end
end
