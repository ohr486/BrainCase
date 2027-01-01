defmodule Mix.Tasks.BrainCase.Factory.RecordActivityTest do
  use ExUnit.Case, async: false

  alias Mix.Tasks.BrainCase.Factory.RecordActivity

  @moduletag :tmp_dir

  setup do
    # Mix.shell().info の出力を、テストの出力に混ぜない
    Mix.shell(Mix.Shell.Process)
    on_exit(fn -> Mix.shell(Mix.Shell.IO) end)
  end

  @user %{"login" => "someone", "type" => "User"}

  defp inputs do
    %{
      issues: [
        %{
          "number" => 12,
          "user" => @user,
          "labels" => [%{"name" => "worker:local-agent"}],
          "created_at" => "2027-01-01T01:00:00Z"
        }
      ],
      pull_requests: [],
      issue_events: [],
      comments: [
        %{
          "id" => 5,
          "user" => @user,
          "issue_url" => "https://api.github.com/repos/o/r/issues/99",
          "body" => "本文",
          "created_at" => "2027-01-01T02:00:00Z"
        }
      ],
      review_comments: [],
      reviews: []
    }
  end

  defp run_task(dir, inputs, period \\ ["2027-01-01T00:00:00Z", "2027-01-02T00:00:00Z"]) do
    files =
      Enum.flat_map(inputs, fn {name, value} ->
        path = Path.join(dir, "#{name}.json")
        File.write!(path, JSON.encode!(value))
        ["--" <> String.replace(Atom.to_string(name), "_", "-"), path]
      end)

    output = Path.join(dir, "result.json")
    [from, to] = period
    RecordActivity.run(files ++ ["--from", from, "--to", to, "--output", output])
    output |> File.read!() |> JSON.decode!()
  end

  test "期間の中の出来事の行と、書けなかった出来事の理由を書く", %{tmp_dir: dir} do
    result = run_task(dir, inputs())

    assert %{"status" => "ok", "records" => [record], "skipped" => [%{"reason" => reason}]} =
             result

    assert record["event_id"] == "issue_opened:12"
    assert record["worker"] == "local-agent"
    assert reason =~ "#99"
    assert_received {:mix_shell, :info, ["record activity: ok"]}
  end

  test "期間が読めないか、始めが終わりより前でなければ、止める", %{tmp_dir: dir} do
    assert_raise Mix.Error, ~r/--from が UTC の時刻/, fn ->
      run_task(dir, inputs(), ["2027-01-01", "2027-01-02T00:00:00Z"])
    end

    assert_raise Mix.Error, ~r/--to が UTC の時刻/, fn ->
      run_task(dir, inputs(), ["2027-01-01T00:00:00Z", "2027-01-02T00:00:00+09:00"])
    end

    assert_raise Mix.Error, ~r/--from が --to より前ではない/, fn ->
      run_task(dir, inputs(), ["2027-01-02T00:00:00Z", "2027-01-02T00:00:00Z"])
    end
  end

  test "入力の形が違えば、ファイルの名前を添えて止める", %{tmp_dir: dir} do
    assert_raise Mix.Error, ~r/reviews\.json: reviews が JSON の配列ではない/, fn ->
      run_task(dir, %{inputs() | reviews: %{}})
    end
  end

  test "要る引数がなければ、使い方を添えて止める" do
    assert_raise Mix.Error, ~r/使い方/, fn -> RecordActivity.run(["--issues", "x"]) end
  end
end
