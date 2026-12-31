defmodule BrainCase.Factory.IssueCheck.WorkerTest do
  use ExUnit.Case, async: true

  alias BrainCase.Factory.IssueCheck.Issue
  alias BrainCase.Factory.IssueCheck.Template
  alias BrainCase.Factory.IssueCheck.TemplateDir
  alias BrainCase.Factory.IssueCheck.Worker
  alias BrainCase.Factory.Test.IssueTemplates

  @template %Template{
    file: "task.yml",
    labels: ["type:task"],
    required: ["目的", "担い手"],
    headings: ["目的", "担い手", "高リスクに当たるか"]
  }

  defp issue(body),
    do: %Issue{body: body, labels: ["type:task"], created_at: ~U[2026-12-31 00:00:00Z]}

  defp body_with_worker(worker),
    do: "### 目的\n\nx\n\n### 担い手\n\n#{worker}\n\n### 高リスクに当たるか\n\n当たらない"

  describe "label/2" do
    test "担い手の欄の選択肢から、担い手のラベルを読む" do
      assert Worker.label(issue(body_with_worker("工場 (worker:factory)")), @template) ==
               "worker:factory"

      assert Worker.label(issue(body_with_worker("手元のエージェント (worker:local-agent)")), @template) ==
               "worker:local-agent"

      assert Worker.label(issue(body_with_worker("人 (worker:human)")), @template) ==
               "worker:human"
    end

    test "決まったラベルのほかは読まない (誰でも書ける本文から、ないラベルを付けない)" do
      assert Worker.label(issue(body_with_worker("ほか (worker:other)")), @template) == nil
      assert Worker.label(issue(body_with_worker("工場 (type:bug)")), @template) == nil
      # 接頭辞が worker: でないラベルは読まない
      assert Worker.label(issue(body_with_worker("工場 (work:factory)")), @template) == nil
    end

    test "ラベルが行の終わりの括弧にないときは読まない" do
      assert Worker.label(issue(body_with_worker("worker:factory")), @template) == nil
      assert Worker.label(issue(body_with_worker("(worker:factory) です")), @template) == nil
    end

    test "ほかの欄に書いたラベルは読まない" do
      body = "### 目的\n\n工場 (worker:factory)\n\n### 担い手\n\n_No response_"

      assert Worker.label(issue(body), @template) == nil
    end

    test "担い手の欄がないか、本文がない (nil) ときは nil" do
      assert Worker.label(issue("### 目的\n\nx"), @template) == nil
      assert Worker.label(issue(nil), @template) == nil
    end

    test "テンプレートが分からない (nil) か、テンプレートに担い手の欄がないときは nil" do
      body = body_with_worker("工場 (worker:factory)")

      assert Worker.label(issue(body), nil) == nil
      assert Worker.label(issue(body), %{@template | headings: ["目的", "高リスクに当たるか"]}) == nil
    end

    test "リポジトリのテンプレートの担い手の選択肢は、どれも決まったラベルに読め、すべてのラベルがそろう" do
      {:ok, templates} = TemplateDir.load(IssueTemplates.dir())

      for template <- templates do
        options = worker_options(template.file)
        labels = Enum.map(options, &Worker.label(issue(body_with_worker(&1)), template))

        assert Enum.sort(labels) == Enum.sort(Worker.labels()), template.file
      end
    end
  end

  # テンプレートの YAML から、担い手の欄の選択肢を読む
  defp worker_options(file) do
    {:ok, yaml} = YamlElixir.read_from_file(Path.join(IssueTemplates.dir(), file))

    yaml["body"]
    |> Enum.find(&(get_in(&1, ["attributes", "label"]) == Worker.heading()))
    |> get_in(["attributes", "options"])
  end
end
