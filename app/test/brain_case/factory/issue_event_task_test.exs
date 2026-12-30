defmodule BrainCase.Factory.IssueEventTaskTest do
  use ExUnit.Case, async: false

  alias BrainCase.Factory.IssueEventTask

  @switches [event: :string, output: :string, extra: :string]
  @usage "mix example --event <e> --output <o>"

  describe "parse_args!/4" do
    test "--event と --output があれば、読んだ引数を返す" do
      opts =
        IssueEventTask.parse_args!(
          ["--event", "e.json", "--output", "o.json", "--extra", "x"],
          @switches,
          @usage
        )

      assert opts[:event] == "e.json"
      assert opts[:output] == "o.json"
      assert opts[:extra] == "x"
    end

    test "--event か --output がなければ、使い方を示して止める" do
      assert_raise Mix.Error, ~r/--event と --output が要る。使い方: mix example/, fn ->
        IssueEventTask.parse_args!(["--event", "e.json"], @switches, @usage)
      end

      assert_raise Mix.Error, ~r/--event と --output が要る/, fn ->
        IssueEventTask.parse_args!(["--output", "o.json"], @switches, @usage)
      end
    end

    test "要る引数を渡せば、それがそろっているかを確かめる (名前の _ は - にして示す)" do
      switches = [event: :string, output_body: :string]

      assert IssueEventTask.parse_args!(
               ["--event", "e", "--output-body", "b"],
               switches,
               @usage,
               [:event, :output_body]
             )[:output_body] == "b"

      assert_raise Mix.Error, ~r/--event と --output-body が要る/, fn ->
        IssueEventTask.parse_args!(["--event", "e"], switches, @usage, [:event, :output_body])
      end
    end

    test "知らない引数があれば、使い方を示して止める" do
      assert_raise Mix.Error, ~r/知らない引数がある.*--nope.*使い方: mix example/, fn ->
        IssueEventTask.parse_args!(["--nope", "x"], @switches, @usage)
      end
    end

    test "余った引数があれば、止める" do
      assert_raise Mix.Error, ~r/知らない引数がある/, fn ->
        IssueEventTask.parse_args!(
          ["--event", "e", "--output", "o", "rest"],
          @switches,
          @usage
        )
      end
    end
  end

  describe "read_event!/1" do
    @describetag :tmp_dir

    test "ファイルの中身を返す", %{tmp_dir: dir} do
      path = Path.join(dir, "event.json")
      File.write!(path, ~s({"a": 1}))

      assert IssueEventTask.read_event!(path) == ~s({"a": 1})
    end

    test "読めなければ、場所と理由を示して止める", %{tmp_dir: dir} do
      path = Path.join(dir, "missing.json")

      assert_raise Mix.Error, ~r/missing\.json: イベントのファイルを読めない \(no such file/, fn ->
        IssueEventTask.read_event!(path)
      end
    end
  end

  describe "ok!/1" do
    test "{:ok, value} なら value を返す" do
      assert IssueEventTask.ok!({:ok, 42}) == 42
    end

    test "{:error, message} なら message で止める" do
      assert_raise Mix.Error, "壊れている", fn -> IssueEventTask.ok!({:error, "壊れている"}) end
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

      IssueEventTask.write_result!(path, result, "example")

      assert path |> File.read!() |> JSON.decode!() == result
      assert_received {:mix_shell, :info, ["example: complete"]}
    end
  end
end
