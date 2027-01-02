defmodule BrainCase.Factory.MixTaskTest do
  use ExUnit.Case, async: false

  alias BrainCase.Factory.MixTask

  @switches [event: :string, output: :string, extra: :string]
  @usage "mix example --event <e> --output <o>"
  @required [:event, :output]

  describe "parse_args!/4" do
    test "--event と --output があれば、読んだ引数を返す" do
      opts =
        MixTask.parse_args!(
          ["--event", "e.json", "--output", "o.json", "--extra", "x"],
          @switches,
          @usage,
          @required
        )

      assert opts[:event] == "e.json"
      assert opts[:output] == "o.json"
      assert opts[:extra] == "x"
    end

    test "--event か --output がなければ、使い方を示して止める" do
      assert_raise Mix.Error, ~r/--event と --output が要る。使い方: mix example/, fn ->
        MixTask.parse_args!(["--event", "e.json"], @switches, @usage, @required)
      end

      assert_raise Mix.Error, ~r/--event と --output が要る/, fn ->
        MixTask.parse_args!(["--output", "o.json"], @switches, @usage, @required)
      end
    end

    test "要る引数を渡せば、それがそろっているかを確かめる (名前の _ は - にして示す)" do
      switches = [event: :string, output_body: :string]

      assert MixTask.parse_args!(
               ["--event", "e", "--output-body", "b"],
               switches,
               @usage,
               [:event, :output_body]
             )[:output_body] == "b"

      assert_raise Mix.Error, ~r/--event と --output-body が要る/, fn ->
        MixTask.parse_args!(["--event", "e"], switches, @usage, [:event, :output_body])
      end
    end

    test "知らない引数があれば、使い方を示して止める" do
      assert_raise Mix.Error, ~r/知らない引数がある.*--nope.*使い方: mix example/, fn ->
        MixTask.parse_args!(["--nope", "x"], @switches, @usage, @required)
      end
    end

    test "余った引数があれば、止める" do
      assert_raise Mix.Error, ~r/知らない引数がある/, fn ->
        MixTask.parse_args!(
          ["--event", "e", "--output", "o", "rest"],
          @switches,
          @usage,
          @required
        )
      end
    end
  end

  describe "period!/2" do
    test "UTC の時刻の期間なら、{from, to} を返す" do
      assert MixTask.period!("2027-01-01T00:00:00Z", "2027-01-02T00:00:00Z") ==
               {~U[2027-01-01 00:00:00Z], ~U[2027-01-02 00:00:00Z]}
    end

    test "時刻の形が違えば、どの引数かを示して止める" do
      assert_raise Mix.Error, ~r/--from が UTC の時刻/, fn ->
        MixTask.period!("2027-01-01", "2027-01-02T00:00:00Z")
      end

      # UTC でない時刻は、時差を直さずに止める
      assert_raise Mix.Error, ~r/--to が UTC の時刻/, fn ->
        MixTask.period!("2027-01-01T00:00:00Z", "2027-01-02T09:00:00+09:00")
      end
    end

    test "始まりが終わりより前でなければ、止める" do
      assert_raise Mix.Error, ~r/--from が --to より前ではない/, fn ->
        MixTask.period!("2027-01-02T00:00:00Z", "2027-01-02T00:00:00Z")
      end
    end
  end

  describe "read_file!/1" do
    @describetag :tmp_dir

    test "ファイルの中身を返す", %{tmp_dir: dir} do
      path = Path.join(dir, "input.json")
      File.write!(path, ~s({"a": 1}))

      assert MixTask.read_file!(path) == ~s({"a": 1})
    end

    test "読めなければ、場所と理由を示して止める", %{tmp_dir: dir} do
      path = Path.join(dir, "missing.json")

      assert_raise Mix.Error, ~r/missing\.json: ファイルを読めない \(no such file/, fn ->
        MixTask.read_file!(path)
      end
    end
  end

  describe "read_rows!/2" do
    @describetag :tmp_dir

    defp activity_line(event_id, occurred_at) do
      JSON.encode!(%{
        "schema" => 1,
        "event_id" => event_id,
        "event" => "issue_opened",
        "kind" => "issue",
        "number" => 1,
        "actor_role" => "human",
        "work_issue" => 1,
        "worker" => "factory",
        "label" => nil,
        "review_state" => nil,
        "occurred_at" => occurred_at
      })
    end

    test "種類のディレクトリの .jsonl を名前の順に読み、数えなかった行は記録のディレクトリからの相対のパスで返す",
         %{tmp_dir: dir} do
      events = Path.join(dir, "activity/events")
      File.mkdir_p!(events)

      File.write!(
        Path.join(events, "2027-01.jsonl"),
        activity_line("b", "2027-01-01T00:00:00Z") <> "\n"
      )

      File.write!(
        Path.join(events, "2026-12.jsonl"),
        activity_line("a", "2026-12-31T00:00:00Z") <> "\n{壊れた行\n"
      )

      # 読まないもの: .jsonl でないファイルと、ほかの種類のディレクトリ
      File.write!(Path.join(events, "memo.txt"), activity_line("c", "2027-01-02T00:00:00Z"))
      File.mkdir_p!(Path.join(dir, "factory/agent_runs"))
      File.write!(Path.join(dir, "factory/agent_runs/2027-01.jsonl"), "{壊れた行\n")

      assert {rows, [ignored]} = MixTask.read_rows!(dir, :activity_events)
      assert Enum.map(rows, & &1.event_id) == ["a", "b"]
      assert %{"file" => "activity/events/2026-12.jsonl", "line" => 2} = ignored
    end

    test "ファイルがなければ、行も数えなかった行も空", %{tmp_dir: dir} do
      assert MixTask.read_rows!(dir, :activity_events) == {[], []}
    end
  end

  describe "ok!/1" do
    test "{:ok, value} なら value を返す" do
      assert MixTask.ok!({:ok, 42}) == 42
    end

    test "{:error, message} なら message で止める" do
      assert_raise Mix.Error, "壊れている", fn -> MixTask.ok!({:error, "壊れている"}) end
    end
  end

  describe "write_result!/3" do
    @describetag :tmp_dir

    setup do
      Mix.shell(Mix.Shell.Process)
      on_exit(fn -> Mix.shell(Mix.Shell.IO) end)
    end

    test "結果を JSON で書き、状態をシェルに出す", %{tmp_dir: dir} do
      path = Path.join(dir, "result.json")
      result = %{"status" => "complete", "comment" => "ok"}

      MixTask.write_result!(path, result, "example")

      assert path |> File.read!() |> JSON.decode!() == result
      assert_received {:mix_shell, :info, ["example: complete"]}
    end
  end
end
