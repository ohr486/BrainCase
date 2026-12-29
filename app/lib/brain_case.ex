defmodule BrainCase do
  @moduledoc """
  BrainCase は、Software Factory と Dark Software Factory を実現するためのツール群である。

  判断の基準は docs/policy/、設計の判断は docs/adr/ にある (試し。マージしない)。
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
