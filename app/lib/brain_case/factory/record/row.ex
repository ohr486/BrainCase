defmodule BrainCase.Factory.Record.Row do
  @moduledoc """
  記録のファイル (JSON Lines。`BrainCase.Factory.Record` の「記録のファイル」) の行を読み、構造体にする。
  記録を数える (`BrainCase.Factory.Record.Count`) ための境界で、外のデータを一度だけ読む
  (ソフトウェアアーキテクチャの ADR の決まり7)。

  - `:agent_runs` の行は `BrainCase.Factory.Record.Row.AgentRun`、`:pull_requests` の行は
    `BrainCase.Factory.Record.Row.PullRequest`、`:activity_events` の行は `BrainCase.Factory.Record.Row.ActivityEvent`
    にする。数えるのに使う項目だけを持つ
  - 記録の形の版 (`schema`) が知らない値の行と、壊れた行 (JSON のオブジェクトとして読めない、項目の値の形が違う、
    実行の種類 (`job_type`) と結果 (`result`)、出来事の種類 (`event`) などが記録の形の表にない値) は、
    数えずに、ファイルと行の番号と理由を返す (黙って捨てない)。ほかの行は読む
  - 空の行は飛ばす

  記録のファイルは、記録のワークフローだけが書き (記録だけのブランチの ruleset)、書くときに形を確かめている
  (`BrainCase.Factory.Record.new_lines/3`)。それでも、形の版が上がったときと、人が ruleset を止めて直したときに備えて、
  読むときにも確かめる。

  公開の API (同じ ADR の決まり3): 記録を数える Mix のタスク (`mix brain_case.factory.count_records`、
  `count_activity`) が、共通の処理 (`BrainCase.Factory.MixTask.read_rows!/2`) を通して呼ぶ。
  """

  alias BrainCase.Factory.Record
  alias BrainCase.Factory.Record.Input

  # 記録の形の表 (templates/brain/README.md) にある値。ほかの値の行は、数え方が変わらないよう数えない
  @job_types ~w(implement fix review)
  @results ~w(success no_pr max_turns max_budget timeout error cancelled)
  # 利用状況の表 (templates/brain/README.md の「利用状況」) にある値。書く側 (`BrainCase.Factory.Activity`) の値から作らず、
  # 正本の表に照らす。書く側が表にない値を書き始めたら、数え方が決まっていないので数えずに ignored に出す
  @events ~w(issue_opened issue_closed issue_reopened pr_opened pr_merged pr_closed pr_reopened review_submitted
             review_comment_created factory_review_created comment_created label_added label_removed)
  @kinds ~w(issue pull_request)
  @actor_roles ~w(human factory workflow bot)
  @workers ~w(factory local-agent human)
  @review_states ~w(approved changes_requested commented dismissed)

  defmodule AgentRun do
    @moduledoc """
    エージェントの実行の記録 (`agent_runs`) の1行のうち、数えるのに使う項目。項目の意味は
    templates/brain/README.md の「工場の実行の記録」の表にある。
    """

    @enforce_keys [
      :issue_number,
      :pr_number,
      :run_id,
      :run_attempt,
      :job_type,
      :result,
      :cost_usd,
      :finished_at
    ]
    defstruct @enforce_keys

    @type t :: %__MODULE__{
            issue_number: pos_integer(),
            pr_number: pos_integer() | nil,
            run_id: pos_integer(),
            run_attempt: pos_integer(),
            job_type: String.t(),
            result: String.t(),
            cost_usd: number() | nil,
            finished_at: DateTime.t()
          }
  end

  defmodule PullRequest do
    @moduledoc """
    PR の記録 (`pull_requests`) の1行のうち、数えるのに使う項目。項目の意味は
    templates/brain/README.md の「工場の実行の記録」の表にある。
    """

    @enforce_keys [
      :issue_number,
      :pr_number,
      :merged,
      :fix_requests,
      :human_pushes,
      :ready_at,
      :opened_at,
      :checks_passed_at,
      :closed_at
    ]
    defstruct @enforce_keys

    @type t :: %__MODULE__{
            issue_number: pos_integer(),
            pr_number: pos_integer(),
            merged: boolean(),
            fix_requests: non_neg_integer(),
            human_pushes: non_neg_integer(),
            ready_at: DateTime.t() | nil,
            opened_at: DateTime.t(),
            checks_passed_at: DateTime.t() | nil,
            closed_at: DateTime.t()
          }
  end

  defmodule ActivityEvent do
    @moduledoc """
    利用状況 (`activity_events`) の1行のうち、数えるのに使う項目。項目の意味は
    templates/brain/README.md の「利用状況」の表にある。
    """

    @enforce_keys [
      :event_id,
      :event,
      :kind,
      :number,
      :actor_role,
      :work_issue,
      :worker,
      :label,
      :review_state,
      :occurred_at
    ]
    defstruct @enforce_keys

    @type t :: %__MODULE__{
            event_id: String.t(),
            event: String.t(),
            kind: String.t(),
            number: pos_integer(),
            actor_role: String.t() | nil,
            work_issue: pos_integer() | nil,
            worker: String.t() | nil,
            label: String.t() | nil,
            review_state: String.t() | nil,
            occurred_at: DateTime.t()
          }
  end

  @typedoc "数えなかった行。file: 記録のディレクトリからの相対のパス。line: 1 から数えた行の番号"
  @type ignored :: %{required(String.t()) => String.t() | pos_integer()}

  @doc """
  記録のファイルの中身 (`content`) を読み、構造体にした行と、数えなかった行を返す。
  `file` は、数えなかった行に添えるファイルの名前 (記録のディレクトリからの相対のパス)。
  """
  @spec parse(Record.kind(), String.t(), String.t()) ::
          {[AgentRun.t()] | [PullRequest.t()] | [ActivityEvent.t()], [ignored()]}
  def parse(kind, file, content) do
    results =
      content
      |> String.split("\n")
      |> Enum.with_index(1)
      |> Enum.reject(fn {line, _number} -> String.trim(line) == "" end)
      |> Enum.map(fn {line, number} ->
        {parse_line(kind, line, "#{file} の #{number} 行目"), number}
      end)

    rows = for {{:ok, row}, _number} <- results, do: row

    ignored =
      for {{:error, reason}, number} <- results,
          do: %{"file" => file, "line" => number, "reason" => reason}

    {rows, ignored}
  end

  defp parse_line(kind, line, what) do
    with {:ok, map} <- Input.object(line, what),
         :ok <- schema(map, what) do
      build(kind, map, what)
    end
  end

  defp schema(map, what) do
    if map["schema"] == Record.schema(),
      do: :ok,
      else: {:error, "#{what}: 記録の形の版 (schema) が #{inspect(map["schema"])} で、数え方を知らない"}
  end

  defp build(:agent_runs, map, what) do
    with {:ok, issue_number} <- Input.pos_integer(map, "issue_number", what),
         {:ok, pr_number} <- Input.optional_pos_integer(map, "pr_number", what),
         {:ok, run_id} <- Input.pos_integer(map, "run_id", what),
         {:ok, run_attempt} <- Input.pos_integer(map, "run_attempt", what),
         {:ok, job_type} <- one_of(map, "job_type", @job_types, what),
         {:ok, result} <- one_of(map, "result", @results, what),
         {:ok, cost_usd} <- Input.optional_number(map, "cost_usd", what),
         {:ok, finished_at} <- Input.time(map, "finished_at", what) do
      {:ok,
       %AgentRun{
         issue_number: issue_number,
         pr_number: pr_number,
         run_id: run_id,
         run_attempt: run_attempt,
         job_type: job_type,
         result: result,
         cost_usd: cost_usd,
         finished_at: finished_at
       }}
    end
  end

  defp build(:pull_requests, map, what) do
    with {:ok, issue_number} <- Input.pos_integer(map, "issue_number", what),
         {:ok, pr_number} <- Input.pos_integer(map, "pr_number", what),
         {:ok, merged} <- boolean(map, "merged", what),
         {:ok, fix_requests} <- non_neg_integer(map, "fix_requests", what),
         {:ok, human_pushes} <- non_neg_integer(map, "human_pushes", what),
         {:ok, ready_at} <- Input.optional_time(map, "ready_at", what),
         {:ok, opened_at} <- Input.time(map, "opened_at", what),
         {:ok, checks_passed_at} <- Input.optional_time(map, "checks_passed_at", what),
         {:ok, closed_at} <- Input.time(map, "closed_at", what) do
      {:ok,
       %PullRequest{
         issue_number: issue_number,
         pr_number: pr_number,
         merged: merged,
         fix_requests: fix_requests,
         human_pushes: human_pushes,
         ready_at: ready_at,
         opened_at: opened_at,
         checks_passed_at: checks_passed_at,
         closed_at: closed_at
       }}
    end
  end

  defp build(:activity_events, map, what) do
    with {:ok, event_id} <- Input.string(map, "event_id", what),
         {:ok, event} <- one_of(map, "event", @events, what),
         {:ok, kind} <- one_of(map, "kind", @kinds, what),
         {:ok, number} <- Input.pos_integer(map, "number", what),
         {:ok, actor_role} <- optional_one_of(map, "actor_role", @actor_roles, what),
         {:ok, work_issue} <- Input.optional_pos_integer(map, "work_issue", what),
         {:ok, worker} <- optional_one_of(map, "worker", @workers, what),
         {:ok, label} <- Input.optional_string(map, "label", what),
         {:ok, review_state} <- optional_one_of(map, "review_state", @review_states, what),
         {:ok, occurred_at} <- Input.time(map, "occurred_at", what) do
      {:ok,
       %ActivityEvent{
         event_id: event_id,
         event: event,
         kind: kind,
         number: number,
         actor_role: actor_role,
         work_issue: work_issue,
         worker: worker,
         label: label,
         review_state: review_state,
         occurred_at: occurred_at
       }}
    end
  end

  defp optional_one_of(map, key, values, what) do
    if Map.get(map, key) == nil,
      do: {:ok, nil},
      else: one_of(map, key, values, what)
  end

  defp one_of(map, key, values, what) do
    with {:ok, value} <- Input.string(map, key, what) do
      if value in values,
        do: {:ok, value},
        else: {:error, "#{what}.#{key} が #{Enum.join(values, "、")} のどれでもない (#{value})"}
    end
  end

  defp boolean(map, key, what) do
    case Map.get(map, key) do
      value when is_boolean(value) -> {:ok, value}
      _other -> {:error, "#{what}.#{key} が true でも false でもない"}
    end
  end

  defp non_neg_integer(map, key, what) do
    case Input.optional_non_neg_integer(map, key, what) do
      {:ok, nil} -> {:error, "#{what}.#{key} が 0 以上の整数ではない"}
      other -> other
    end
  end
end
