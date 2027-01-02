defmodule BrainCase do
  @moduledoc """
  BrainCase は、Software Factory と Dark Software Factory を実現するためのツール群である。

  判断の基準は docs/policy/ と brain/policy/、設計の判断は brain/adr/ にある。

  ## コードの組み立て方

  コードは、機能ごとの名前空間 (`BrainCase.<機能>`) に分けてある。機能の外から
  呼んでよいのは、その機能の最上位のモジュールか、`@moduledoc` に「公開の API」と
  書いたモジュールだけである。決まりは
  brain/adr/2026-12-30-software-architecture.md (ソフトウェアアーキテクチャの ADR) にある。

  ## 今ある機能

  - `BrainCase.Factory` (工場の判断。`app/lib/brain_case/factory/`): 最上位の
    モジュールはなく、外から呼ぶのは `@moduledoc` に「公開の API」と書いたモジュール
    である。工場の守りに当たるコード (このディレクトリと、
    `app/lib/mix/tasks/brain_case.factory.*`、`app/test/brain_case/factory/`) なので、
    工場のエージェントは編集しない。決まりは
    brain/adr/2026-12-30-factory-decisions-in-elixir.md (工場の判断の ADR) にある。
  - `BrainCase.Docs` (文書のチェック。`app/lib/brain_case/docs/`): 最上位の
    モジュールはなく、外から呼ぶのは `@moduledoc` に「公開の API」と書いたモジュール
    である。起動のたびに読む文書の字数の上限を確かめる (CI の `docs size`)。
    必須のチェックの判断をするので、工場の守りのコードに含める (工場のエージェントは編集しない)。
  """

  @doc """
  アプリの版を返す。`app/mix.exs` の `version` と同じ文字列。

  ## 例

      iex> is_binary(BrainCase.version())
      true
  """
  @spec version() :: String.t()
  def version do
    :brain_case |> Application.spec(:vsn) |> to_string()
  end
end
