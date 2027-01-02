# プロパティベーステストを今のコードに入れるかの調査メモ

検証の手法のうち、プロパティベーステストを今の Elixir のコードに入れるかを決める前に、エージェントに下調べさせた結果 (2027-01-02 時点。[Issue #101](https://github.com/ohr486/BrainCase/issues/101))。M2 を終えた見直しで、人が「今の Elixir のコードを良くするのに効くので、M3 に入る前に入れるかを考える」と決めた ([roadmap.md](../../plan/roadmap.md)、PR #182)。

- 事実には出典を添える。印の意味: [確] は一次の情報 (公式の文書、ソース、パッケージの登録の情報、手元で動かした結果) で確かめたこと、[意] は意見、[推] は調べた人の推測
- 版や保守の状態は変わりやすいので、判断に使う前に出典を確かめ直す
- 最後の「案」は、人と決めるための叩き台で、まだ決めたものではない

## 前提 (今の BrainCase)

- `app/` のテストは 312 件で、どれも例を書いたテスト (example-based)。カバレッジは 99.68% (基準は 90%)。品質ゲートは `make check` と CI の `elixir / test` (`mix test --cover --warnings-as-errors`)
- 本体のコードは、ほぼすべてが工場の守りの場所 (`app/lib/brain_case/factory/`、テストは `app/test/brain_case/factory/`) にある。守りのコードは、守りの場所の中のモジュールと標準のもの、依存だけを使い、工場のエージェントには編集させず、人がレビューする ([constraints-and-settings.md](../../policy/constraints-and-settings.md) の「工場の判断の処理」)
- 判断は純粋な関数に置く ([ソフトウェアアーキテクチャの ADR](../2026-12-30-software-architecture.md))。純粋な関数は、入力を作って性質を確かめるプロパティベーステストに向く

## 調査1: Elixir のライブラリ

| ライブラリ | 最新の版 (日付) | ライセンス | 保守の状態 | 使われ方 |
|---|---|---|---|---|
| [StreamData](https://hex.pm/packages/stream_data) | 1.4.0 (2026-07-14) | Apache-2.0 (Hex の登録) | 1年に1〜2回の版。最後の push は 2026-12-22。開いた Issue は3 | ダウンロードは全体で約4,000万、週に約21万 |
| [PropCheck](https://hex.pm/packages/propcheck) (Erlang の PropEr の Elixir の包み) | 1.5.0 (2025-04-21) | GPL-3.0 | その前の版は 2021-11。最後の push は 2025-04-21。開いた Issue は16 | 全体で約176万、週に約1.3万 |
| [PropEr](https://hex.pm/packages/proper) (Erlang) | 1.5.0 (2025-04-02) | GPL-3.0 | その前の版は 2021-05。最後の push は 2026-10-27。開いた Issue は50 | 全体で約730万 |

- [確] 上の数は Hex の API (`hex.pm/api/packages/<名前>`) と GitHub の API (リポジトリの `pushed_at`、`open_issues_count`。PropEr は `proper-testing/proper`) で 2027-01-02 に確かめた。StreamData の GitHub のリポジトリはライセンスを識別できていない (`license` が空) が、Hex の登録は Apache-2.0
- [確] StreamData 1.4.0 は実行時の依存を持たず、Elixir `~> 1.14` を求める (Hex の API の `requirements` と `elixir`)。BrainCase の Elixir (1.20) で動く (下の調査4)
- [確] StreamData は、値を作る部品 (`StreamData`) と、ExUnit で性質を書く `ExUnitProperties` (`property` と `check all`) からなる。失敗したときは、まだ失敗する最も小さい入力に縮めて (shrinking) 出す ([ExUnitProperties](https://hexdocs.pm/stream_data/ExUnitProperties.html))
- [推] PropCheck と PropEr は GPL-3.0 で、テストだけの依存でも、Apache-2.0 の BrainCase に入れると、ライセンスの確かめが要る。どちらも版の間があいている (2021 から 2025)。PropEr のリポジトリは今も更新されているが、PropCheck は 2025-04 から止まっている。StreamData のほうが、ライセンスと版の出方の両方で入れやすい

## 調査2: 品質ゲートへの乗せ方

### 回数と時間

- [確] `check all` は、既定で 100 回、値を作って確かめる (`:max_runs`)。かける時間の上限 (`:max_run_time`。ミリ秒) も決められ、両方を決めると先に届いたほうで止まる。値の大きさ (generation size) は、1回ごとに1ずつ大きくなり、既定では上限がない (`:max_generation_size` で決める) ([ExUnitProperties](https://hexdocs.pm/stream_data/ExUnitProperties.html) の `check/1` の Options)
- [確] `:initial_size`、`:max_runs`、`:max_run_time`、`:max_shrinking_steps` は、プロジェクトの設定のファイル (`config/test.exs` の `config :stream_data`) でも決められる。文書は、CI でだけ回数を増やし、手元を速く保つ使い方を例に挙げている (同じ文書)。今の `app/` には `config/` がないので、この使い方をとるなら、設定のファイルを新しく作ることになる
- [確] ExUnit は、テスト1件に 60 秒の時間の上限を持つ。性質のテストもこれに当たる (下の調査4で、上限に当たって失敗した)

### 失敗の再現

- [確] `check all` の乱数の種 (`:initial_seed`) は、既定で ExUnit の種を使う。そのため、`mix test --seed <種>` で同じ値が作られ、失敗を再現できる。文書も、種を自分で決めず、ExUnit の種に任せることを勧めている ([ExUnitProperties](https://hexdocs.pm/stream_data/ExUnitProperties.html) の `:initial_seed`)
- [確] ExUnit は、実行のはじめに `Running ExUnit with seed: <種>` を出す (手元の `make test` の出力で確かめた)。CI のログにも残る
- [確] 今の `make test` は、`mix test` に引数を渡す口がない (`Makefile` の `test`)。手元で CI の失敗を再現するには、種を渡す口が要る

### CI での振る舞い

- [確] `elixir / test` が動くのは、Elixir に関係するファイル (`app/` など) を変えた PR、develop と main への push、手で動かしたとき (`workflow_dispatch`) である。週に1回の実行では動かない。PR で、変更を見るジョブ (`elixir / changes`) が失敗したときは、Elixir の変更がなくても動く (`.github/workflows/elixir.yml` の `on` とジョブの `if`)
- [推] 種は実行ごとに変わるので、ある PR の CI や、develop と main への push で、その変更と関係のない性質が初めて落ちることがありうる。落ちたのは、前からあった不具合が見つかったということなので、再実行で通して済ませず、種を添えて Issue にする決まりが要る。工場の PR の CI で落ちたときも同じ
- [推] 種を CI で決めておけば (固定の種)、落ちる PR は決まるが、新しい入力を試さなくなり、効き目が薄れる

## 調査3: 守りの場所で使うときの決まり

- [確] 守りのコードが使ってよいのは、守りの場所の中のモジュールと標準のもの、依存 (constraints-and-settings.md)。StreamData は `mix.exs` の依存 (`only: :test`) として入れるので、この決まりの中に収まる
- [確] `mix.exs` の変更と、守りの場所のテストの変更は、どちらも人がレビューする。依存の脆弱性と取り下げは、CI の `elixir / audit` (`mix hex.audit`) と、Dependabot の version updates で見張る ([依存の脆弱性の ADR](../2026-12-29-dependency-vulnerabilities.md))。テストだけの依存もこの対象に入る
- [確] CI と工場のランナーは、`mix deps.get --check-locked` で依存を入れる (`.github/actions/setup-elixir/action.yml`)。テストだけの依存も `mix.lock` に入るので、ほかの依存と同じに扱える
- [推] 値を作る部品 (ジェネレーター) を、守りのテストの間で使い回すなら、守りの場所の中 (`app/test/brain_case/factory/support/`) に置く。今の `mix.exs` が、守りのテストの部品をそこに置くと決めているため

## 調査4: 手元での試し

StreamData 1.4.0 を、コミットしない手元のブランチで `mix.exs` に足し (`only: :test`)、今のコードに4つの性質を書いて、`make test` で動かした (2027-01-02。ブランチは試した後に消した)。

| 性質 | 当てた関数 |
|---|---|
| 利用状況の行は、書いてから読むと元に戻る | `Record.encode/2` と `Record.Row.parse/3` |
| どんな文字列の行も、落ちずに、読めた行か数えなかった行のどちらかになる (行の数が合う) | `Record.Row.parse/3` |
| 利用状況の数え方は、行の並びによらない | `Activity.Count.count/3` |
| チェックボックスを埋めるのは、2回やっても1回と同じで、行の数を変えない | `ChecklistFill.fill/3` |

結果 [確]:

- 既定の 100 回では、4つとも通った。テスト全体の時間は 1.4 秒で、足す前と変わらなかった
- 3,000 回にすると、3つは通り、「どんな文字列の行も」だけが ExUnit の 60 秒の上限に当たって落ちた。値を作るのに時間がかかったためで、不具合ではない。`:max_generation_size: 50` を付けても上限に当たり、`:max_run_time: 20_000` (20 秒) を付けると通った (テスト全体で 74 秒)
- 不具合は見つからなかった。[推] 今のコードは、例を書いたテストで境目の値を細かく確かめてある (カバレッジ 99.68%) ため、100 回と 3,000 回では見つからなかった。性質のテストの効き目は、これから足すコードと、直す前後で性質が壊れていないかを確かめるところに出る

わかったこと [推]:

- 値の作り方 (特に、リストの中に別の作り方を入れたもの) によっては、回数を増やすと時間が急に延びる。回数だけでなく、`:max_run_time` で時間の上限を決めておくのがよい
- 書いてから読むと元に戻る、並びによらない、2回やっても同じ、という性質は、今のコードにそのまま書けた。どれも例を書いたテストでは一部の並びや入力しか確かめていない性質である

## 当てる候補

| 候補 | 性質 | 今の例を書いたテストとの違い |
|---|---|---|
| 記録の行 (`Record.encode/2`、`Record.Row.parse/3`) | 書いてから読むと元に戻る (3種類の記録) | 今は、決めた行で確かめている |
| 記録の行を読む (`Record.Row.parse/3`) | どんな行も落ちずに、読めた行か数えなかった行になる (黙って捨てない) | 壊れた行の例は数種類 |
| 書き足す行 (`Record.new_lines/3`) | 書き足した後の中身にもう一度かけると、新しい行がない (同じ鍵の行を2回書かない) | 今は、決めた例で確かめている |
| 利用状況と工場の実行の記録を数える (`Activity.Count.count/3`、`Record.Count.count/4`) | 行の並びによらない。期間を2つに分けて数えた合計が、まとめて数えた数と同じ (合計の項目。結果待ちなど、期間の終わりで決まる項目は除く) | 並びは変えていない |
| チェックボックスを埋める (`ChecklistFill.fill/3`) | 2回やっても1回と同じ。行の数と、チェックボックスでない行を変えない。コードブロックの中を変えない | 今は、決めた本文で確かめている |
| Issue の本文を見出しで分ける (`IssueCheck.Sections.split/2`)、コードブロック (`CodeFence`) | コードブロックの中の見出しやチェックボックスを拾わない | 例の数は多いが、入れ子や並びの組み合わせは一部 |

## 案 (人と決めるための叩き台)

1. 採るか: StreamData を、テストだけの依存 (`only: :test`) として入れる。PropCheck と PropEr は、ライセンス (GPL-3.0) と版の出方 (どちらも 2021 から 2025 まで版があき、PropCheck は 2025-04 から更新が止まっている) から採らない
2. どこから試すか: 試しで書いた4つ (記録の行の書いて読む、どんな行も落ちずに読む、数え方が並びによらない、チェックボックスを埋めるのが2回やっても同じ) から入れる。回数を増やすと時間の上限に当たった「どんな行も落ちずに読む」には、`:max_run_time` を付ける (案3)。ジェネレーターは `app/test/brain_case/factory/support/` に置く
3. 回数と時間: 既定の 100 回のままにし、時間のかかる性質には `:max_run_time` を付ける。CI でだけ回数を増やすことは、時間を測ってから決める
4. 失敗したとき: 種を変えずに再現できるよう、`make test` に `mix test` の引数を渡す口を足す (例: `make test ARGS="--seed 123"`)。関係のない PR の CI や、develop と main への push で性質が落ちたら、再実行で通さず、種と縮めた入力を添えて Issue にする。この決まりは quality.md か CLAUDE.md に書く (どちらに書くかも決める)
5. 記録のしかた: 部品の選定なので、技術スタックの ADR の「結果」に足すか、小さな ADR にする。品質ゲート (必須のチェック、カバレッジの値) は変えない

決めること: 1 から 5 のそれぞれを採るか。特に、4 の「関係のない PR で落ちたときの扱い」と、5 の「ADR にするか、結果に足すか」。
