defmodule Mix.Tasks.BrainCase.Docs.CheckPreloadedSizeTest do
  use ExUnit.Case, async: false

  alias Mix.Tasks.BrainCase.Docs.CheckPreloadedSize

  @moduletag :tmp_dir

  setup do
    # Mix.shell().info の出力を、テストの出力に混ぜない
    Mix.shell(Mix.Shell.Process)
    on_exit(fn -> Mix.shell(Mix.Shell.IO) end)
  end

  defp write!(dir, path, content) do
    full = Path.join(dir, path)
    File.mkdir_p!(Path.dirname(full))
    File.write!(full, content)
  end

  defp run(dir, limit), do: CheckPreloadedSize.run(["--root", dir, "--limit", to_string(limit)])

  test "CLAUDE.md と取り込むファイルを数え、上限の中なら結果を出して成功で終わる", %{tmp_dir: dir} do
    # CLAUDE.md は "本文\n@brain/a.md\n" の 15 字、a.md は 4 字
    write!(dir, "CLAUDE.md", "本文\n@brain/a.md\n")
    write!(dir, "brain/a.md", "abc\n")

    run(dir, 19)

    assert_received {:mix_shell, :info, [report]}
    assert report =~ "- 合計: 19 字 (上限 19 字)。収まっている"
    refute report =~ "取り込むファイルがない"
    assert report =~ "| `CLAUDE.md` | 15 |"
    assert report =~ "| `brain/a.md` | 4 |"
  end

  test "上限を超えたら、結果を出してから失敗で終わる", %{tmp_dir: dir} do
    write!(dir, "CLAUDE.md", "abcdef")

    assert_raise Mix.Error, ~r/上限を超えた \(6 字、上限 5 字\)/, fn -> run(dir, 5) end
    assert_received {:mix_shell, :info, [report]}
    assert report =~ "超えている"
  end

  test "取り込むファイルがなければ、0 字として数えて結果を出し、上限の中でも失敗で終わる", %{tmp_dir: dir} do
    write!(dir, "CLAUDE.md", "@missing.md\n@other.md\n")

    assert_raise Mix.Error, ~r/取り込むファイルがない \(missing\.md、other\.md\)/, fn -> run(dir, 100) end

    assert_received {:mix_shell, :info, [report]}
    assert report =~ "| `missing.md` | 0 (ファイルがない) |"
    assert report =~ "収まっている"
    assert report =~ "- 取り込むファイルがない: missing.md、other.md。上限の中でも通さない"
  end

  test "上限を超え、取り込むファイルもなければ、両方を知らせて失敗で終わる", %{tmp_dir: dir} do
    write!(dir, "CLAUDE.md", "abcdef\n@missing.md\n")

    error = assert_raise Mix.Error, fn -> run(dir, 5) end
    assert error.message =~ "上限を超えた"
    assert error.message =~ "取り込むファイルがない (missing.md)"
  end

  test "CLAUDE.md がなければ失敗で終わる", %{tmp_dir: dir} do
    assert_raise Mix.Error, ~r/CLAUDE\.md を読めない/, fn -> run(dir, 100) end
  end

  test "取り込むパスがリポジトリの外を指していれば、読まずに失敗で終わる", %{tmp_dir: dir} do
    write!(dir, "CLAUDE.md", "@../outside.md\n")

    assert_raise Mix.Error, ~r/リポジトリの外を指している \(\.\.\/outside\.md\)/, fn -> run(dir, 100) end
    refute_received {:mix_shell, :info, _}
  end

  test "取り込むパスがディレクトリなら、読めないとして失敗で終わる", %{tmp_dir: dir} do
    write!(dir, "CLAUDE.md", "@brain\n")
    File.mkdir_p!(Path.join(dir, "brain"))

    assert_raise Mix.Error, ~r/brain を読めない/, fn -> run(dir, 100) end
  end

  describe "引数" do
    test "--root か --limit がなければ失敗で終わる", %{tmp_dir: dir} do
      assert_raise Mix.Error, ~r/--limit がない/, fn -> CheckPreloadedSize.run(["--root", dir]) end
      assert_raise Mix.Error, ~r/--root がない/, fn -> CheckPreloadedSize.run(["--limit", "1"]) end
    end

    test "--limit が 0 以上の整数でなければ失敗で終わる", %{tmp_dir: dir} do
      for limit <- ["-1", "abc", "1.5", "10字"] do
        assert_raise Mix.Error, ~r/--limit は 0 以上の整数にする/, fn -> run(dir, limit) end
      end
    end

    test "知らない引数があれば失敗で終わる", %{tmp_dir: dir} do
      assert_raise Mix.Error, ~r/知らない引数がある/, fn ->
        CheckPreloadedSize.run(["--root", dir, "--limit", "1", "--max", "2"])
      end

      assert_raise Mix.Error, ~r/知らない引数がある/, fn ->
        CheckPreloadedSize.run(["--root", dir, "--limit", "1", "extra"])
      end
    end
  end

  test "mix help に出る短い説明 (@shortdoc) がある" do
    assert Mix.Task.shortdoc(CheckPreloadedSize) == "起動のたびに読む文書の字数が、上限の中に収まっているかを確かめる"
  end
end
