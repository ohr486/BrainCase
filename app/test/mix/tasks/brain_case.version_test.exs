defmodule Mix.Tasks.BrainCase.VersionTest do
  use ExUnit.Case, async: false

  alias Mix.Tasks.BrainCase.Version

  setup do
    # Mix.shell().info の出力を、テストの出力に混ぜない
    Mix.shell(Mix.Shell.Process)
    on_exit(fn -> Mix.shell(Mix.Shell.IO) end)
  end

  test "BrainCase.version/0 の値を 1 行で出す" do
    Version.run([])

    assert_received {:mix_shell, :info, [version]}
    assert version == BrainCase.version()
    assert version == Mix.Project.config()[:version]
    refute version =~ "\n"
    refute_received {:mix_shell, :info, _}
  end

  test "タスクの名前 (mix brain_case.version) から動かしても、版を 1 行で出す" do
    # rerun は、@requirements を含めてタスクの名前から動かす
    Mix.Task.rerun("brain_case.version", [])

    assert_received {:mix_shell, :info, [version]}
    assert version == BrainCase.version()
    refute_received {:mix_shell, :info, _}
  end

  test "版を読む前に、アプリを読み込む (@requirements に app.config がある)" do
    # テストの環境ではアプリがもう読み込まれているので、上の rerun のテストは
    # @requirements がなくても通る。消したり変えたりしたことは、ここで見つける。
    # (app.config がないと、Application.spec/2 が nil を返し、空の行が出る)
    assert Mix.Task.requirements(Version) == ["app.config"]
  end

  test "mix help に出る短い説明 (@shortdoc) がある" do
    assert Mix.Task.shortdoc(Version) == "BrainCase の版を出す"
  end

  test "知らない引数があれば、使い方を示して止める" do
    assert_raise Mix.Error, ~r/知らない引数.*mix brain_case\.version/, fn ->
      Version.run(["--nope"])
    end
  end
end
