defmodule BrainCase.Docs.StartupSize do
  @moduledoc """
  起動のたびに読む文書 (`CLAUDE.md` と、その中の `@パス` の行で取り込むファイル) の字数を数え、上限の中に
  収まっているかを決める (docs/policy/quality.md の「文書の正本と記録」。上限の値は
  brain/policy/constraints-and-settings.md の品質の `docs size`)。

  数え方は、知らせるだけの表 (`.github/scripts/report-docs-size.sh`) とそろえる。

  - 字数は、文字 (Unicode のコードポイント) の数。`wc -m` と同じで、改行も数える
  - 取り込む行は、起点のファイルの中で、行の全体が `@パス` (空白を含まない) のもの。同じパスが2回あれば、2回数える。
    文の途中の `@パス` と、取り込んだ先の取り込みは数えない (取り込みはこの形で書くと決めてある。
    brain/policy/constraints-and-settings.md の品質の `docs size`)
  - 取り込むファイルがなければ、0 字として数え、ないことを結果に出す

  工場の守りのコードに含める (工場のエージェントは編集しない。必須のチェックの判断をするため)。

  判断だけを置き、ファイルは読まない (ソフトウェアアーキテクチャの ADR の決まり4)。読むのは
  `mix brain_case.docs.check_startup_size` である。

  公開の API (同じ ADR の決まり3): 文書の機能 (`BrainCase.Docs`) の外から呼んでよい。
  """

  @entry "CLAUDE.md"

  @typedoc "数えたファイル。`missing` は、取り込む行にあるのに、ファイルがないこと"
  @type file :: %{path: String.t(), chars: non_neg_integer(), missing: boolean()}

  @typedoc "数えた結果。`within` は、合計が上限以下であること"
  @type result :: %{
          total: non_neg_integer(),
          limit: non_neg_integer(),
          within: boolean(),
          files: [file()]
        }

  @doc """
  起点のファイルの名前 (リポジトリの直下からのパス) を返す。

      iex> BrainCase.Docs.StartupSize.entry()
      "CLAUDE.md"
  """
  @spec entry() :: String.t()
  def entry, do: @entry

  @doc """
  起点のファイルの中身から、取り込むファイルのパスを、書いた順に返す。

      iex> BrainCase.Docs.StartupSize.includes("# 見出し\\n\\n@brain/policy/a.md\\n本文の @b.md は数えない\\n")
      ["brain/policy/a.md"]
  """
  @spec includes(String.t()) :: [String.t()]
  def includes(entry_content) when is_binary(entry_content) do
    ~r/^@(\S+)$/m
    |> Regex.scan(entry_content, capture: :all_but_first)
    |> List.flatten()
  end

  @doc """
  取り込むパスが、リポジトリの中を指しているかを返す。直下からの相対のパスで、`..` を含まないものだけを認める。

      iex> BrainCase.Docs.StartupSize.safe_path?("brain/policy/a.md")
      true
      iex> BrainCase.Docs.StartupSize.safe_path?("../secret.md")
      false
      iex> BrainCase.Docs.StartupSize.safe_path?("/etc/passwd")
      false
  """
  @spec safe_path?(String.t()) :: boolean()
  def safe_path?(path) when is_binary(path) do
    Path.type(path) == :relative and ".." not in Path.split(path)
  end

  @doc """
  文字 (Unicode のコードポイント) の数を返す。

      iex> BrainCase.Docs.StartupSize.chars("文書\\n")
      3
  """
  @spec chars(String.t()) :: non_neg_integer()
  def chars(content) when is_binary(content), do: content |> String.codepoints() |> length()

  @doc """
  数えるファイルの中身 (パスと、中身か `:missing` の組。起点のファイルを先頭にする) と上限から、結果を返す。
  合計が上限と同じときは、収まっているとする。

      iex> BrainCase.Docs.StartupSize.check([{"CLAUDE.md", "ab"}, {"a.md", :missing}], 2)
      %{
        total: 2,
        limit: 2,
        within: true,
        files: [
          %{path: "CLAUDE.md", chars: 2, missing: false},
          %{path: "a.md", chars: 0, missing: true}
        ]
      }
  """
  @spec check([{String.t(), String.t() | :missing}], non_neg_integer()) :: result()
  def check(contents, limit) when is_list(contents) and is_integer(limit) and limit >= 0 do
    files = Enum.map(contents, &count_file/1)
    total = files |> Enum.map(& &1.chars) |> Enum.sum()

    %{total: total, limit: limit, within: total <= limit, files: files}
  end

  defp count_file({path, :missing}), do: %{path: path, chars: 0, missing: true}

  defp count_file({path, content}) when is_binary(content),
    do: %{path: path, chars: chars(content), missing: false}
end
