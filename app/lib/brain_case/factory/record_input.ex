defmodule BrainCase.Factory.RecordInput do
  @moduledoc """
  工場の実行の記録 (`BrainCase.Factory.RunRecord` と `BrainCase.Factory.PrRecord`) の入力を読むときに共通の、
  JSON の値の取り出し方。入力は、GitHub の REST API の JSON と、工場のワークフローが書いた JSON である。

  外のデータを境界で一度だけ読み、判断の関数には構造体を渡す (ソフトウェアアーキテクチャの ADR の決まり7)。
  ここには読み方だけを置き、判断は置かない。

  どの関数も、読めないときは `{:error, 文}` を返す。文の `what` には、入力の名前 (例: `jobs[0]`) を渡す。

  公開の API (同じ ADR の決まり3): 工場の機能 (`BrainCase.Factory`) の中の、記録の入力を読むモジュールから呼ぶ。
  """

  @type result(value) :: {:ok, value} | {:error, String.t()}

  @doc "JSON のオブジェクトを読む"
  @spec object(String.t(), String.t()) :: result(map())
  def object(json, what) do
    case JSON.decode(json) do
      {:ok, value} when is_map(value) -> {:ok, value}
      {:ok, _other} -> {:error, "#{what} が JSON のオブジェクトではない"}
      {:error, reason} -> {:error, "#{what} が JSON として読めない (#{inspect(reason)})"}
    end
  end

  @doc "JSON の、オブジェクトの配列を読む"
  @spec list(String.t(), String.t()) :: result([map()])
  def list(json, what) do
    case JSON.decode(json) do
      {:ok, value} when is_list(value) -> objects(value, what)
      {:ok, _other} -> {:error, "#{what} が JSON の配列ではない"}
      {:error, reason} -> {:error, "#{what} が JSON として読めない (#{inspect(reason)})"}
    end
  end

  @doc "値が、オブジェクトの配列かを確かめる"
  @spec objects(term(), String.t()) :: result([map()])
  def objects(values, what) when is_list(values) do
    if Enum.all?(values, &is_map/1),
      do: {:ok, values},
      else: {:error, "#{what} の要素が JSON のオブジェクトではない"}
  end

  def objects(_values, what), do: {:error, "#{what} が配列ではない"}

  @doc "配列の要素を、番号を添えて1つずつ読む。1つでも読めなければ、最初のエラーを返す"
  @spec map_all([map()], String.t(), (map(), String.t() -> result(value))) :: result([value])
        when value: term()
  def map_all(items, what, fun) do
    items
    |> Enum.with_index()
    |> Enum.reduce_while({:ok, []}, fn {item, index}, {:ok, acc} ->
      case fun.(item, "#{what}[#{index}]") do
        {:ok, value} -> {:cont, {:ok, [value | acc]}}
        {:error, _message} = error -> {:halt, error}
      end
    end)
    |> reverse_ok()
  end

  defp reverse_ok({:ok, values}), do: {:ok, Enum.reverse(values)}
  defp reverse_ok(error), do: error

  @doc "正の整数を取り出す"
  @spec pos_integer(map(), String.t(), String.t()) :: result(pos_integer())
  def pos_integer(map, key, what) do
    case Map.get(map, key) do
      value when is_integer(value) and value > 0 -> {:ok, value}
      _other -> {:error, "#{what}.#{key} が正の整数ではない"}
    end
  end

  @doc "正の整数か null を取り出す"
  @spec optional_pos_integer(map(), String.t(), String.t()) :: result(pos_integer() | nil)
  def optional_pos_integer(map, key, what) do
    case Map.get(map, key) do
      nil -> {:ok, nil}
      value when is_integer(value) and value > 0 -> {:ok, value}
      _other -> {:error, "#{what}.#{key} が正の整数でも null でもない"}
    end
  end

  @doc "0 以上の整数か null を取り出す"
  @spec optional_non_neg_integer(map(), String.t(), String.t()) ::
          result(non_neg_integer() | nil)
  def optional_non_neg_integer(map, key, what) do
    case Map.get(map, key) do
      nil -> {:ok, nil}
      value when is_integer(value) and value >= 0 -> {:ok, value}
      _other -> {:error, "#{what}.#{key} が 0 以上の整数でも null でもない"}
    end
  end

  @doc "0 以上の数か null を取り出す"
  @spec optional_number(map(), String.t(), String.t()) :: result(number() | nil)
  def optional_number(map, key, what) do
    case Map.get(map, key) do
      nil -> {:ok, nil}
      value when is_number(value) and value >= 0 -> {:ok, value}
      _other -> {:error, "#{what}.#{key} が 0 以上の数でも null でもない"}
    end
  end

  @doc "文字列を取り出す"
  @spec string(map(), String.t(), String.t()) :: result(String.t())
  def string(map, key, what) do
    case Map.get(map, key) do
      value when is_binary(value) -> {:ok, value}
      _other -> {:error, "#{what}.#{key} が文字列ではない"}
    end
  end

  @doc "文字列か null を取り出す"
  @spec optional_string(map(), String.t(), String.t()) :: result(String.t() | nil)
  def optional_string(map, key, what) do
    case Map.get(map, key) do
      value when is_binary(value) or is_nil(value) -> {:ok, value}
      _other -> {:error, "#{what}.#{key} が文字列でも null でもない"}
    end
  end

  @doc "true か false を取り出す。ないか null なら false にする"
  @spec boolean(map(), String.t(), String.t()) :: result(boolean())
  def boolean(map, key, what) do
    case Map.get(map, key) do
      value when is_boolean(value) -> {:ok, value}
      nil -> {:ok, false}
      _other -> {:error, "#{what}.#{key} が true でも false でもない"}
    end
  end

  @doc "オブジェクトを取り出す"
  @spec object_field(map(), String.t(), String.t()) :: result(map())
  def object_field(map, key, what) do
    case Map.get(map, key) do
      value when is_map(value) -> {:ok, value}
      _other -> {:error, "#{what}.#{key} がオブジェクトではない"}
    end
  end

  @doc "ISO 8601 の時刻を取り出し、UTC の秒までの時刻にする"
  @spec time(map(), String.t(), String.t()) :: result(DateTime.t())
  def time(map, key, what) do
    case optional_time(map, key, what) do
      {:ok, nil} -> {:error, "#{what}.#{key} が時刻ではない"}
      other -> other
    end
  end

  @doc "ISO 8601 の時刻か null を取り出す"
  @spec optional_time(map(), String.t(), String.t()) :: result(DateTime.t() | nil)
  def optional_time(map, key, what) do
    with value when is_binary(value) <- Map.get(map, key),
         {:ok, time, _offset} <- DateTime.from_iso8601(value) do
      {:ok, DateTime.truncate(time, :second)}
    else
      nil -> {:ok, nil}
      _other -> {:error, "#{what}.#{key} が ISO 8601 の時刻でも null でもない"}
    end
  end

  @doc "時刻を、記録に書く形 (`2027-01-01T00:00:00Z`) にする。nil は nil のまま"
  @spec format_time(DateTime.t() | nil) :: String.t() | nil
  def format_time(nil), do: nil
  def format_time(%DateTime{} = time), do: DateTime.to_iso8601(time)
end
