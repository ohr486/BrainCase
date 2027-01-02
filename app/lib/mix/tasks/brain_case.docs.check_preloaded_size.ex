defmodule Mix.Tasks.BrainCase.Docs.CheckPreloadedSize do
  @shortdoc "起動のたびに読む文書の字数が、上限の中に収まっているかを確かめる"

  @moduledoc """
  起動のたびに読む文書 (`CLAUDE.md` と、その中の `@パス` の行で取り込むファイル) の字数を数え、上限を超えたら
  失敗で終わる (BrainCase.Docs.Preloaded)。CI の `docs size` のジョブ (`.github/workflows/ci.yml`) と、
  手元の `make docs-size` が動かす。

      mix brain_case.docs.check_preloaded_size --root .. --limit 25000

  - `--root`: リポジトリの直下のディレクトリ (`CLAUDE.md` がある所)
  - `--limit`: 上限の字数 (0 以上の整数)。値の正本は CI のワークフローに置く (工場のエージェントが緩められない場所)

  結果は、Markdown の行で Mix のシェルに出す (CI ではジョブのまとめに足す)。取り込むファイルがないときも、結果を出して
  から失敗で終わる (ないファイルは 0 字として数え、ないことを出す)。`CLAUDE.md` がないとき、取り込むパスがリポジトリの
  外を指すとき、引数が足りないか形が違うときも、失敗で終わる。
  """

  use Mix.Task

  alias BrainCase.Docs.Preloaded

  @switches [root: :string, limit: :string]
  @usage "mix brain_case.docs.check_preloaded_size --root <リポジトリの直下> --limit <上限の字数>"

  @impl Mix.Task
  def run(args) do
    {root, limit} = parse_args!(args)
    entry_content = read_entry!(root)

    contents = [
      {Preloaded.entry(), entry_content}
      | Enum.map(includes!(entry_content), &read_include(root, &1))
    ]

    result = Preloaded.check(contents, limit)

    Mix.shell().info(report(result))

    unless result.ok, do: Mix.raise(failure(result))
  end

  defp failure(result) do
    over =
      if result.within,
        do: [],
        else: [
          "起動のたびに読む文書が上限を超えた (#{result.total} 字、上限 #{result.limit} 字)。" <>
            "決まりを足すときは、ほかの文を削るか、正本の別の文書に移す。上限を上げるのは、品質ゲートを緩める変更として人が承認する"
        ]

    missing =
      if result.missing == [],
        do: [],
        else: [
          "取り込むファイルがない (#{Enum.join(result.missing, "、")})。" <>
            "CLAUDE.md の `@パス` の行を、今のファイルの場所に直す"
        ]

    Enum.join(over ++ missing, "\n")
  end

  defp parse_args!(args) do
    case OptionParser.parse(args, strict: @switches) do
      {opts, [], []} -> {required!(opts, :root), parse_limit!(required!(opts, :limit))}
      _ -> Mix.raise("知らない引数がある。使い方: #{@usage}")
    end
  end

  defp required!(opts, key) do
    opts[key] || Mix.raise("--#{key} がない。使い方: #{@usage}")
  end

  defp parse_limit!(value) do
    case Integer.parse(value) do
      {limit, ""} when limit >= 0 -> limit
      _ -> Mix.raise("--limit は 0 以上の整数にする (#{inspect(value)})。使い方: #{@usage}")
    end
  end

  defp read_entry!(root) do
    path = Path.join(root, Preloaded.entry())

    case File.read(path) do
      {:ok, content} -> content
      {:error, reason} -> Mix.raise("#{path} を読めない (#{:file.format_error(reason)})")
    end
  end

  defp includes!(entry_content) do
    paths = Preloaded.includes(entry_content)

    case Enum.reject(paths, &Preloaded.safe_path?/1) do
      [] -> paths
      unsafe -> Mix.raise("取り込むパスが、リポジトリの外を指している (#{Enum.join(unsafe, "、")})")
    end
  end

  defp read_include(root, path) do
    case File.read(Path.join(root, path)) do
      {:ok, content} -> {path, content}
      {:error, :enoent} -> {path, :missing}
      {:error, reason} -> Mix.raise("#{path} を読めない (#{:file.format_error(reason)})")
    end
  end

  defp report(result) do
    verdict = if result.within, do: "収まっている", else: "超えている"

    rows =
      Enum.map(result.files, fn file ->
        note = if file.missing, do: " (ファイルがない)", else: ""
        "| `#{file.path}` | #{file.chars}#{note} |"
      end)

    # 落ちた理由がジョブのまとめからも分かるよう、ないファイルは上限と別の行で出す
    missing =
      if result.missing == [],
        do: [],
        else: ["- 取り込むファイルがない: #{Enum.join(result.missing, "、")}。上限の中でも通さない"]

    Enum.join(
      [
        "## 起動のたびに読む文書の上限",
        "",
        "- 合計: #{result.total} 字 (上限 #{result.limit} 字)。#{verdict}"
      ] ++
        missing ++
        [
          "",
          "| ファイル | 字数 |",
          "|---|---:|"
          | rows
        ],
      "\n"
    )
  end
end
