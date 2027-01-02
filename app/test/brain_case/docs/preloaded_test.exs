defmodule BrainCase.Docs.PreloadedTest do
  @moduledoc false
  # 起動のたびに読む文書の字数と、上限の中に収まっているかの判断のテスト
  use ExUnit.Case, async: true
  use ExUnitProperties

  alias BrainCase.Docs.Preloaded

  doctest Preloaded

  describe "includes/1" do
    test "行の全体が @パス のものだけを、書いた順に返す" do
      content = """
      # CLAUDE.md

      @brain/policy/b.md
      本文の中の @x.md は数えない
        @indented.md
      @with space.md
      @a.md
      """

      assert Preloaded.includes(content) == ["brain/policy/b.md", "a.md"]
    end

    test "同じパスが2回あれば、2回返す (知らせるだけの表の数え方とそろえる)" do
      assert Preloaded.includes("@a.md\n@a.md\n") == ["a.md", "a.md"]
    end

    test "最後の行に改行がなくても読む" do
      assert Preloaded.includes("本文\n@a.md") == ["a.md"]
    end

    test "取り込む行がなければ空" do
      assert Preloaded.includes("本文だけ\n") == []
    end
  end

  describe "safe_path?/1" do
    test "リポジトリの外を指すパスを認めない" do
      for path <- ["../a.md", "brain/../../a.md", "/etc/passwd"] do
        refute Preloaded.safe_path?(path), path
      end
    end

    test "リポジトリの中の相対のパスを認める" do
      for path <- ["a.md", "brain/policy/a.md", "./a.md", "a..b.md"] do
        assert Preloaded.safe_path?(path), path
      end
    end
  end

  describe "chars/1" do
    test "書記素ではなく、コードポイントを数える (wc -m と同じ)" do
      # 「が」を、「か」と結合する濁点の2つのコードポイントで書いたもの
      assert Preloaded.chars("か\u3099") == 2
      assert Preloaded.chars("が") == 1
    end

    test "改行も数える" do
      assert Preloaded.chars("a\nb\n") == 4
      assert Preloaded.chars("") == 0
    end
  end

  describe "check/2" do
    test "合計が上限と同じなら収まっていて、1つ超えたら収まっていない" do
      assert %{within: true, ok: true} = Preloaded.check([{"CLAUDE.md", "abc"}], 3)
      assert %{within: false, ok: false} = Preloaded.check([{"CLAUDE.md", "abcd"}], 3)
    end

    test "ないファイルは 0 字として数え、ないことを出し、上限の中でも通さない" do
      result = Preloaded.check([{"CLAUDE.md", "ab"}, {"a.md", :missing}, {"b.md", "c"}], 10)

      assert result.total == 3
      assert result.within
      assert result.missing == ["a.md"]
      refute result.ok

      assert Enum.map(result.files, &{&1.path, &1.chars, &1.missing}) == [
               {"CLAUDE.md", 2, false},
               {"a.md", 0, true},
               {"b.md", 1, false}
             ]
    end

    property "合計はファイルごとの字数の和で、上限以下のときだけ収まっている" do
      check all(
              texts <- list_of(one_of([string(:printable), constant(:missing)]), max_length: 5),
              limit <- non_negative_integer()
            ) do
        contents = texts |> Enum.with_index() |> Enum.map(fn {text, i} -> {"f#{i}.md", text} end)
        result = Preloaded.check(contents, limit)

        expected =
          texts
          |> Enum.map(fn t -> if t == :missing, do: 0, else: Preloaded.chars(t) end)
          |> Enum.sum()

        assert result.total == expected
        assert result.within == expected <= limit

        assert result.missing ==
                 for({t, i} <- Enum.with_index(texts), t == :missing, do: "f#{i}.md")

        assert result.ok == (result.within and result.missing == [])
        assert result.limit == limit
        assert length(result.files) == length(contents)
      end
    end
  end
end
