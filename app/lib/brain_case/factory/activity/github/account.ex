defmodule BrainCase.Factory.Activity.GitHub.Account do
  @moduledoc """
  GitHub の API の JSON の、出来事を動かしたアカウント (`user` や `actor` のオブジェクト) を読み、構造体にする。

  名前は、GitHub の API の `actor` ではなく `Account` にする (Elixir では、actor はプロセス (アクターモデル) と読めるため)。
  記録の項目 `actor_role` は、GitHub の出来事の言葉なので、そのままにする。

  ログイン名は、役目 (`BrainCase.Factory.Activity.role/1`) を決めるためだけに読み、記録には書かない
  (templates/brain/README.md の「利用状況」。constraints.md の A-6)。

  公開の API (ソフトウェアアーキテクチャの ADR の決まり3): 利用状況のモジュール (`BrainCase.Factory.Activity.*`) から呼ぶ。
  """

  alias BrainCase.Factory.Record.Input

  @enforce_keys [:login, :type]
  defstruct [:login, :type]

  @typedoc "login: ログイン名。type: アカウントの種類 (`User`、`Bot` など。ないときは nil)"
  @type t :: %__MODULE__{login: String.t(), type: String.t() | nil}

  @doc """
  `map` の `key` のアカウントを読む。アカウントが `null` (API が動かしたものを返さないとき) なら nil を返す。
  消えたアカウントは、GitHub が多くの場合 `ghost` (種類は `User`) で返すので、nil ではなく、そのアカウントとして読む。
  """
  @spec field(map(), String.t(), String.t()) :: Input.result(t() | nil)
  def field(map, key, what) do
    case Map.get(map, key) do
      nil -> {:ok, nil}
      account when is_map(account) -> parse(account, "#{what}.#{key}")
      _other -> {:error, "#{what}.#{key} がオブジェクトでも null でもない"}
    end
  end

  defp parse(account, what) do
    with {:ok, login} <- Input.string(account, "login", what),
         {:ok, type} <- Input.optional_string(account, "type", what) do
      {:ok, %__MODULE__{login: login, type: type}}
    end
  end
end
