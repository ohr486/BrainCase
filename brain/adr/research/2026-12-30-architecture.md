# BrainCase 本体のソフトウェアアーキテクチャのための調査メモ

BrainCase 本体のソフトウェアアーキテクチャの方針 ([Issue #49](https://github.com/ohr486/BrainCase/issues/49)) を ADR で決める前に、エージェントに下調べさせた結果 (2026-12-30 時点)。いきなり方針を決めず、トレンドと事例の調査から進めることを、2026-12-30 に人が決めた。

- 事実には出典を添える。印の意味: [確] は一次の情報 (公式の文書、ソース、リポジトリのファイル) で確かめたこと、[意] はブログや講演やフォーラムの意見、[推] は調べた人の推測
- 版や製品の状態は変わりやすいので、判断に使う前に出典を確かめ直す
- 最後の「判断の軸の案」と「候補の案」は、ADR で決めるための叩き台で、まだ決めたものではない
- 最初の版は、言語と道具と実例に寄っていた。人の指摘で、設計パターン (調査5)、競合の Symphony (調査2)、書籍の一覧 (付録) を足した (同じ日)

## 前提 (今の BrainCase)

- 言語は Elixir ([技術スタックの ADR](../2026-12-28-tech-stack.md))。Phoenix は画面が要るときに使う予定で、まだ入れていない。データベースもない
- `app/lib/` は約1,070行で、ほとんどが Issue の仕組みのコード (Issue の本文を読んで、やることを JSON で出す)
- 将来は、GitHub の Issue や PR を扱い、AI のエージェントの実行を回す、常駐のシステムになる見込み
- コードは主に AI のエージェントが書き、人がレビューする。品質ゲートは `mix format`、`--warnings-as-errors`、`credo --strict`、Dialyzer、`mix test --cover` (90%)
- [工場の判断の ADR](../2026-12-30-factory-decisions-in-elixir.md) で、判断の処理は GitHub に通信せず、やることをデータで出し、GitHub の操作はワークフローに残すと決めた。工場の守りのコードは、守りの場所の外の BrainCase のモジュールに頼らない

## 調査1: Elixir と Phoenix のコミュニティの慣習と道具

版と保守の状態は Hex と GitHub で確かめた [確]: Elixir 1.20.5 (2026-10-29)、Phoenix 1.8.19 (2026-12-14)、Boundary 0.12.1 (2026-12-16)、Ash 3.43.2 (2026-12-29)、Mox 1.3.2 (2026-09-11)。どれも保守されている。

### Phoenix の contexts と scopes

- [確] context は、データの読み書きと検証をまとめる普通のモジュールで、「context が公開の API で、ほかのモジュールは非公開」とする。中の分け方は自由。名前は境界が伝わるもの (`Users` より `Accounts`) を勧める。context が別の context を呼ぶことは認めている ([contexts](https://phoenix.hexdocs.pm/contexts.html)、[FAQ](https://phoenix.hexdocs.pm/faq.html)、[cross context boundaries](https://phoenix.hexdocs.pm/cross_context_boundaries.html))
- [確] 1.8 で scopes が入った。今のユーザーなどを持つ構造体を context の関数の第1引数に取り、データを持ち主に絞ることを既定にする ([scopes](https://phoenix.hexdocs.pm/scopes.html)、[1.8 のリリースの記事](https://www.phoenixframework.org/blog/phoenix-1-8-released))
- [確] 公式のガイドと FAQ には、DDD という語は出てこない
- 向く場面: Phoenix と Ecto でリソースを中心に作るアプリ。画面も DB もない今の BrainCase では、「公開の API をまとめるモジュール」という考え方としてだけ使える

### Boundary (依存の向きを機械で確かめる)

- [確] mix のコンパイラとして動く。モジュールを名前の接頭辞で boundary にまとめ、依存してよい boundary (`deps`) と、外から呼んでよいモジュール (`exports`) を確かめる。違反はコンパイラの警告で、`--warnings-as-errors` で失敗にできる ([リポジトリ](https://github.com/sasa1977/boundary)、[Hex](https://hex.pm/packages/boundary))
- [確] コアチームのものではない (作者は Saša Jurić)。0.12.1 が 2026-12-16 に出ている
- [意] 作者は、プロジェクトを core と interface の2つの boundary に分け、interface → core の向きだけを許す構成を勧める。core は外部のサービスとの通信も含む立場で、通信を外に出すヘキサゴナルとは違う ([連載の記事](https://medium.com/very-big-things/towards-maintainable-elixir-the-core-and-the-interface-c267f0da43))
- 向く場面: umbrella にせず、1つのプロジェクトのまま依存の向きを CI で止めたいとき。向かない場面: 境界をまだ決められない初期 (設定が先回りになる)

### umbrella と、1つの mix のプロジェクト

- [確] Elixir 1.19 までの公式ガイドは、umbrella を「複数のアプリを管理する便宜」とし、子のアプリは設定と依存を共有するので完全には切り離せないと書いていた ([1.19 のガイド](https://elixir.hexdocs.pm/1.19/dependencies-and-umbrella-projects.html))。1.20 のガイドの目次から、この章はなくなっている (理由は確かめられなかった)
- [意] José Valim は、小さなチームには umbrella にしない1つのプロジェクトを勧めている ([フォーラム](https://elixirforum.com/t/architecting-systems-with-elixir/50349))。コミュニティの意見は割れている

### Ash Framework

- [確] Resource と Action を宣言し、永続化、認可、API などを拡張で作る、宣言型のフレームワーク。公式も「まだニッチ」「単純な CRUD のためのものではない」とし、学ぶ手間が大きいことを認めている ([What is Ash](https://ash.hexdocs.pm/what-is-ash.html))
- 向く場面: 多くのリソースを持つ、DB が中心のアプリ。向かない場面: DB がなく、外部の API と判断が中心の小さな常駐の処理

### behaviour と Mox、functional core

- [確] Mox は「behaviour に基づく mock しか作らない」を原則にする。差し替える実装は、設定から読むか引数で渡す。テストを `async: true` で回せる ([Mox](https://mox.hexdocs.pm/Mox.html))
- [意] José Valim は、behaviour で契約をはっきりさせ、依存はまず引数で渡し、できないときに設定を使うことを勧める ([Mocks and explicit contracts](https://dashbit.co/blog/mocks-and-explicit-contracts)、2015)
- [確] 書籍 "Designing Elixir Systems with OTP" (2019) は、プロセスを持たず外部のサービスも呼ばない functional core に業務の処理の大半を置き、プロセスと supervisor は境界の側に置く ([出版社のページ](https://pragprog.com/titles/jgotp/designing-elixir-systems-with-otp/))
- [確] Elixir と Phoenix の公式の文書には、DDD、クリーンアーキテクチャ、ヘキサゴナルを名指しした記述は見当たらなかった。[意] 「behaviour = ポート、実装 = アダプター、Mox で差し替える」が、ヘキサゴナルの Elixir 版として広く使われている (パターンそのものは調査5)

### OTP の supervision tree とコードの分け方

- [確] Elixir 公式の anti-patterns は、プロセスは実行時の性質 (並行、共有の資源、失敗の隔離) のためだけに使い、コードの整理はモジュールと関数でするとしている (要らないプロセスでコードを整理することを問題にする) ([Process-related anti-patterns](https://elixir.hexdocs.pm/process-anti-patterns.html)、[Design-related anti-patterns](https://elixir.hexdocs.pm/design-anti-patterns.html))
- [推] プロセスにする理由 (状態を1か所で直列にする、など) があっても、判断はプロセスの外の純粋な関数に置くほうが、テストとレビューがしやすい
- supervision tree (実行時の構造) とモジュールの境界 (コードの構造) は別の軸で、一致させる必要はない

## 調査2: 実際のプロジェクトの組み立て方

9つの公開のリポジトリを取得し、`mix.exs`、`lib/` の構成、CI、テストの設定を実際に見た (Symphony は 2026-09-15 のコミット、ほかは 2026-12 の末のコミット)。行数は `lib/` の `.ex` の行数、`@spec` は grep で数えた目安。

| プロジェクト | 種類と規模 | lib/ の分け方 | 外部とのやりとりの切り離し | 境界の機械の確かめ | 型 |
|---|---|---|---|---|---|
| [Oban](https://github.com/oban-bg/oban) | ライブラリ (常駐のプロセスを回す)、約14,300行 | 機能ごと。差し替える部品は `engines/`、`notifiers/` などに実装を並べる | behaviour と設定。テスト用の実装 (`Inline`、`Isolated`) を持ち、Mox は使わない | なし | Dialyzer を厳しく (`:underspecs` など) |
| [Broadway](https://github.com/dashbitco/broadway) | ライブラリ、約4,700行 | 小さく平ら | `Producer` などの behaviour。外のサービスの実装は本体にない | なし | `@spec` は少ない。Dialyzer なし |
| [hex.pm](https://github.com/hexpm/hexpm) | Phoenix のアプリ (常駐)、約97,000行 | `hexpm/` (contexts) と `hexpm_web/` | behaviour と `Application.get_env` の `*_impl` で、CDN、HTTP など10を超えるものを差し替える。テストは Mox | なし | Dialyzer なし |
| [Plausible](https://github.com/plausible/analytics) | Phoenix のアプリ (常駐)、約79,000行 | contexts と web。Oban のワーカーを1ファイルに1つ | hex.pm と同じ型 (HTTP のクライアントの behaviour と Mox) | なし | Dialyzer を CI で |
| [Supabase Realtime](https://github.com/supabase/realtime) | Phoenix のアプリ (常駐、クラスタ)、約45,700行 | 機能ごと。直下の `ARCHITECTURE.md` で流れと言葉を説明する | 差し替えはほとんどなく、本物の DB と Mimic (実行時の差し替え) でテストする | なし | Dialyzer を CI で |
| [Firezone](https://github.com/firezone/firezone) | Phoenix のアプリ (常駐の制御の面)、約177,000行 | contexts の中で、DB に触る処理を `Xxx.Database` に分ける。外部のサービスはサービスごとのディレクトリ | behaviour は使わず、HTTP の層だけを Req.Test で差し替える | 独自の Credo のチェックが10 (ほかのモジュールの `Database` を直接呼ばない、など)。直下に `CLAUDE.md` | Dialyzer を CI で |
| [Livebook](https://github.com/livebook-dev/livebook) | アプリ (常駐のサーバー)、約68,000行 | 機能ごと (`runtime/`、`file_system/` など) | behaviour ではなく protocol で差し替える (struct ごとの実装) | なし | `@spec` は多いが Dialyzer なし |
| [Jido](https://github.com/agentjido/jido) | AI のエージェントのライブラリ (OTP のアクター)、約90,000行 | 層ごと。`AGENTS.md` に依存の向きを書く | 判断は、新しい状態と、副作用の依頼を表すデータ (Directive) を返す純粋な処理。副作用は別のプロセスが行う | Reach (hex のパッケージ) で層の依存の向きを CI で止める。`docs/adr/` もある | `@spec` が一番多く、Dialyzer を CI で |
| [Symphony](https://github.com/openai/symphony) | 課題管理のボードからコーディングエージェントを回す常駐のアプリ (OpenAI の仕様と参照実装。BrainCase の競合)、約13,100行 | 機能ごとで平ら。トラッカーの種類ごとのディレクトリ (adapter、HTTP のクライアント、エージェントのツール)。観測の画面は Phoenix で別の名前空間 | トラッカーだけを behaviour にし、テスト用のインメモリの実装を持つ。Mox は使わない。判断する側は読む操作だけに頼り、書き込みはエージェントのツールが行う | なし (`credo --strict` は動かすが、独自の Credo のチェックはない。`--warnings-as-errors` もない) | 公開の関数に `@spec` を置くことを独自の mix タスクで強制し、Dialyzer を CI で |

共通する型 [確]:

- Phoenix のアプリは `lib/<app>/` (中身) と `lib/<app>_web/` (画面と API) の2つに分け、中身は機能ごと (contexts) にする。umbrella を使うものは9つの中になかった
- 外部のサービスは、サービスごとのディレクトリかモジュールに閉じ込める
- 差し替えの仕組みは、ほとんどが behaviour と設定 (Livebook は protocol)
- 常駐の処理は、OTP のプロセスか Oban のワーカーで回す

分かれているところ [確]:

- 外の切り離し方は4つの流派がある: behaviour と Mox (hex.pm、Plausible)、HTTP の層だけを差し替える (Firezone)、実行時に差し替える (Realtime、Jido)、実装を部品として並べる (Oban、Livebook、Symphony のテスト用のインメモリの実装)
- 境界を機械で確かめているのは2つだけで、やり方は違う (Firezone は独自の Credo のチェック、Jido は Reach)。Boundary を使うものは1つもなく、`mix xref` を CI で使うものもなかった
- 判断を純粋な処理に分けることを文書で明示しているのは Jido だけ。[推] ほかは、context の関数の中で判断と DB や HTTP の呼び出しが混ざりやすい

### Symphony から見えること (競合)

[ポジショニング](../../policy/positioning.md) で「考え方が一番近い」とした競合。告知は 2026-04-27 ([記事](https://openai.com/index/open-source-codex-orchestration-symphony/))。リポジトリのファイルは、コミット `be10a1b` で見た。

- [確] 言語を問わない仕様 (`SPEC.md`、約2,300行) と、唯一の実装である Elixir の参照実装からなる。README は「好きなエージェントに仕様から作らせる」か「実験的な参照実装を使う」かを選ばせる。告知は、Elixir を選んだ理由を「並行のプロセスを組み合わせて監督する基本の道具が優れている」とし、単独の製品として保守する予定はないと書く。Apache-2.0 ([README](https://github.com/openai/symphony/blob/be10a1b79df723d6d7612b5651c8522704dafb2e/README.md))
- [確] 仕様は、部品の責務、状態機械、ポーリング・照合・リトライのやり方、安全の不変条件を決め、モジュールの分け方は実装に任せる。仕様は6つの層 (Policy、Configuration、Coordination、Execution、Integration、Observability) で説明するが、実装のディレクトリはこの層の形になっていない。汎用のワークフローエンジンと、チケットや PR を操作するロジックを本体に持つことは、仕様の non-goal ([SPEC.md](https://github.com/openai/symphony/blob/be10a1b79df723d6d7612b5651c8522704dafb2e/SPEC.md))
- [確] 判断する側 (オーケストレーター) は、トラッカーの読む操作にだけ頼る。チケットの書き換えはエージェントがツールで行い、ツールは Symphony のプロセスの中で Symphony の認証の情報を使って動く。子のエージェントにトークンを渡さない (仕様は §3.3 で、トラッカーの秘密の環境変数を子のプロセスに引き継がないことを SHOULD NOT で求め、実装は子のプロセスの環境からそれを外す) ([tracker.ex](https://github.com/openai/symphony/blob/be10a1b79df723d6d7612b5651c8522704dafb2e/elixir/lib/symphony_elixir/tracker.ex)、[SPEC.md](https://github.com/openai/symphony/blob/be10a1b79df723d6d7612b5651c8522704dafb2e/SPEC.md)、[app_server.ex](https://github.com/openai/symphony/blob/be10a1b79df723d6d7612b5651c8522704dafb2e/elixir/lib/symphony_elixir/codex/app_server.ex))
- [確] 次に何をするかの判断 (候補の選び方、並べ替え、並行数の枠、リトライ) は、約2,000行の GenServer の中の非公開の関数にある。テストのために `*_for_test` の公開の関数を15出している。カバレッジの閾値は 100% だが、オーケストレーターなど中心のモジュールを計測から外している ([orchestrator.ex](https://github.com/openai/symphony/blob/be10a1b79df723d6d7612b5651c8522704dafb2e/elixir/lib/symphony_elixir/orchestrator.ex)、[mix.exs](https://github.com/openai/symphony/blob/be10a1b79df723d6d7612b5651c8522704dafb2e/elixir/mix.exs))
- [確] 状態を変えるのは1つの権威 (オーケストレーター) だけにして、二重の起動を防ぐ。オーケストレーターと、課題ごとの実行を起こす Task.Supervisor を `one_for_all` で組にする。永続の DB を持たず、再起動したらトラッカーとファイルシステムから状態を戻す ([agent_runtime_supervisor.ex](https://github.com/openai/symphony/blob/be10a1b79df723d6d7612b5651c8522704dafb2e/elixir/lib/symphony_elixir/agent_runtime_supervisor.ex)、[SPEC.md](https://github.com/openai/symphony/blob/be10a1b79df723d6d7612b5651c8522704dafb2e/SPEC.md) の §7.4)
- [確] `elixir/AGENTS.md` は、「単純さはプロジェクトの制約」「余計な抽象と先回りの柔軟さを押し返す」「振る舞いを変えたら、同じ変更で仕様も直す」と書く。テストは mock だけのものより、本物の OTP のプロセスを動かす狭いテストを好む ([AGENTS.md](https://github.com/openai/symphony/blob/be10a1b79df723d6d7612b5651c8522704dafb2e/elixir/AGENTS.md))。ADR はない
- [推] BrainCase が真似できる点: 判断する側を読むだけにして書き込みを外に出すこと (工場の判断の ADR と同じ向き)、外部を behaviour 1つに絞ってインメモリの実装を持つこと、状態を GitHub から戻して DB を持たないこと、状態の変更を1つの権威で直列にすること
- [推] 反面教師: オーケストレーターをプロセスにする理由 (状態を1か所で直列にする) はあるが、判断がそのプロセスの中に埋まり、テストのための穴とカバレッジの除外で補っている。判断をプロセスの外の純粋なモジュールに分ける理由になる (調査1)
- [推] 前提の違い: Symphony は1台のホストに常駐し、エージェントを子のプロセスとして動かす。BrainCase は GitHub Actions のランナーとジョブの分離に頼り、隔離も道具の安全の ADR で強く縛る

## 調査3: AI のエージェントが主に書くコードの組み立て方 (2025〜2026)

- [確] Anthropic (Claude Code の公式の文書): 指示 (CLAUDE.md など) はモデルが従うかを決めるもので、必ず守らせたい線は hook、deny、CI などの仕組みに移す。CLAUDE.md は短くし、アーキテクチャやファイルの配置の説明は書かない (エージェントはリポジトリを読める)。終わったかを測るもの (テスト、型、lint、CI) を持たせる。アーキテクチャそのもの (層の分け方) の指針は見当たらなかった ([Best practices](https://code.claude.com/docs/en/best-practices))
- [確] OpenAI の社内の事例 (自社の製品の宣伝の面もある): AGENTS.md は短い目次にし、知識は構造をもった `docs/` に置く。業務の領域ごとに決まった層を置き、依存は前の向きにだけ許し、専用の linter と構造のテストで機械的に守る。lint のメッセージに直し方を書いて、エージェントへの指示として使う。境界でデータの形をパースする。エージェントは悪いパターンも真似するので、決まりを機械のルールにし、ずれを定期的に直す ([Harness engineering](https://openai.com/index/harness-engineering/)、2026-02)
- [確] GitHub が 2,500 を超える agents.md を調べた結果: コマンドを冒頭に置く、説明より実例、触ってはいけないものをはっきり書く、小さく始めて間違いが出たら足す ([記事](https://github.blog/ai-and-ml/github-copilot/how-to-write-a-great-agents-md-lessons-from-over-2500-repositories/)、2025-11)
- [確] Phoenix 1.8 の `mix phx.new` は、既定で AGENTS.md を作る。中身は構造の指針ではなく、モデルがよく間違える点を埋める短い決まり (テストで `start_supervised!/1` を使う、`Process.sleep` を避ける、HTTP には Req を使う、など)。依存のライブラリの決まりを集める usage_rules (Ash のプロジェクト) もある ([usage_rules](https://usage-rules.hexdocs.pm/readme.html))
- [意] José Valim は、不変のデータと明示の入出力、警告の方針、型の推論が、AI が書くコードに向くと主張している (言語の作者による擁護で、宣伝の色がある) ([記事](https://dashbit.co/blog/why-elixir-best-language-for-ai)、2026-02)
- 確かめられなかったこと: Elixir のコアチームによる、エージェント向けのアーキテクチャの指針 (Phoenix の AGENTS.md と usage_rules 以外)

## 調査4: Elixir の型

- [確] Elixir は 1.17 (2024-06) から集合論的な型の推論を少しずつ入れ、1.20 (2026-06) で、型の注釈を書かずにすべてのプログラムで型を推論し、段階的にチェックするところまで来た。違反は、渡す型と受ける型が交わらないときだけ出す (誤検知を少なくする作り) ([1.20 のリリースの記事](https://elixir-lang.org/blog/2026/06/03/elixir-v1-20-0-released/))
- [確] 利用者が書く型の注釈は、まだ使えない。次の段階が型つきの構造体、その次が型のシグネチャで、日付は決まっていない。Erlang の typespec は、型のシグネチャが入る段階で言語から外す予定 ([2026-01 の記事](https://elixir-lang.org/blog/2026/01/09/type-inference-of-all-and-next-15/)、[型の文書](https://elixir.hexdocs.pm/main/gradual-set-theoretic-types.html))
- [確] Dialyzer について、コアチームの公式の見解は見当たらなかった。[意] フォーラムでは、型のシグネチャが入るまではインターフェースを書き残すために使う、という意見と、文書の役にしか立たないという意見に分かれる ([フォーラム](https://elixirforum.com/t/are-you-using-dialyzer-in-2026/75342))
- [推] 今の推論は、パターン、ガード、構造体から型を得る。外 (GitHub の API の JSON) から来るデータを境界で構造体に変え、内側ではパターンマッチで扱う作りにすると、今の推論も、将来の型つきの構造体も効きやすい。typespec を厚く書く投資は、後で書き換えが要る

## 調査5: 設計パターン

言語に依らない設計パターンの、一次の出典と核になる考えと、Elixir での扱われ方。書籍の書誌は付録にまとめた。

### パターンごと

- **DDD (ドメイン駆動設計)**
  - [確] Eric Evans の書籍 (2003)。要約は著者の会社の [DDD Reference](https://www.domainlanguage.com/ddd/reference/)。戦略的設計は、モデルが一貫して通じる範囲を「境界づけられたコンテキスト」として切り、その中で言葉 (ユビキタス言語) をそろえる ([Fowler の解説](https://martinfowler.com/bliki/BoundedContext.html))。戦術的設計は、エンティティ、値オブジェクト、集約、リポジトリ、ドメインイベントでモデルを組む
  - [確] Elixir では、CQRS とイベントソーシングのライブラリ [Commanded](https://github.com/commanded/commanded) があり、その教材が書籍 "Building Conduit"
  - [推] 戦略的設計は、用語集をすでに持つ BrainCase にそのまま合う。戦術的設計の部品は OOP を前提にした形が多く、Elixir では構造体とモジュールと純粋な関数で表す。Commanded とイベントソーシングは、DB もない今には重い
- **ヘキサゴナル (ポートとアダプター)**
  - [確] Alistair Cockburn の記事 (2005-01) ([記事](https://alistair.cockburn.us/hexagonal-architecture/))。アプリケーションの中心を外 (UI、DB、外の API) から切り離し、外とは目的ごとの口 (ポート) を通して話し、技術ごとの実装 (アダプター) を差し替える。層の数は決めず、内と外の2つだけ
  - [推] José Valim の "Mocks and explicit contracts" (調査1) は、behaviour を契約にしてテストで差し替える考えで、実質はポートとアダプターと読める。[意] Elixir では behaviour をポートにする形が定番とされる ([フォーラム](https://elixirforum.com/t/hexagonal-architecture-in-elixir/32225))
  - [推] 工場の判断の ADR (判断は通信せず、やることを JSON で出す) は、出口を1つのポートにした形と読める。差し替える相手が1つしかない口までポートにすると、間接の層が増えるだけになる
- **オニオン**
  - [確] Jeffrey Palermo の記事 (2008-07) ([記事](https://jeffreypalermo.com/2008/07/the-onion-architecture-part-1/))。ドメインモデル、ドメインサービス、アプリケーションサービス、外側のインフラと UI の同心円で、依存は内向きだけ
  - [意] Elixir で名前を挙げて使う例は少ない。[推] 層の数を先に決めるので、小さく始めるには重い
- **クリーンアーキテクチャ**
  - [確] Robert C. Martin のブログ (2012-08) と書籍 (2017) ([ブログ](https://blog.cleancoder.com/uncle-bob/2012/08/13/the-clean-architecture.html))。ヘキサゴナルやオニオンなどを1つにまとめ、Entities、Use Cases、Interface Adapters、Frameworks & Drivers の4つの円に「ソースの依存は内向きだけ」という依存の規則を課す
  - [意] 4つの円をそのまま Elixir に写すと冗長になる、という意見がある。Boundary の作者の core と interface の2つに分ける構成 (調査1) は、依存の規則を軽くした形と言える
  - [推] 依存の規則は採る価値がある。円の構成や Presenter、DTO をそろえる形は、今の規模に合わない
- **Functional Core, Imperative Shell**
  - [確] Gary Bernhardt の講演 [Boundaries](https://www.destroyallsoftware.com/talks/boundaries) (2012) と、同じ名前の[スクリーンキャスト](https://www.destroyallsoftware.com/screencasts/catalog/functional-core-imperative-shell) (有料)。判断は副作用のない純粋な関数の芯に集め、入出力と状態は薄い殻に置き、部品の間は単純な値で渡す
  - [確] 書籍 "Designing Elixir Systems with OTP" は、functional core、境界、ライフサイクル、ワーカーの層で組み立てる (調査1)。[推] この考えを Elixir の道具 (プロセスと supervisor) に当てはめたものと読める
  - [推] 工場の判断の ADR の形 (判断は純粋、操作はワークフロー) はこれそのもの。殻が厚くなったときの分け方は、このパターンだけでは決まらない
- **関数型のドメインモデリング**
  - [確] Scott Wlaschin の書籍 "Domain Modeling Made Functional" (2018) と記事 [Making illegal states unrepresentable](https://fsharpforfunandprofit.com/posts/designing-with-types-making-illegal-states-unrepresentable/)。ドメインを型で表し、ありえない状態を作れなくする。業務の流れは、入力の型から出力の型への関数のパイプラインとして書く
  - [確] Alexis King の [Parse, don't validate](https://lexi-lambda.github.io/blog/2019/11/05/parse-don-t-validate/) (2019)。境界で入力を確かめて捨てるのではなく、より強い形に変換して (パースして)、その結果を後の処理に渡す
  - [推] Elixir は F# ほど型で強制できないが、構造体と `@enforce_keys`、`{:ok, _} | {:error, _}`、境界でのパースで近づけられ、型の推論 (調査4) も効きやすくなる。GitHub の JSON を境界で構造体にする設計と合う
- **縦割り (Vertical Slice) とモジュラーモノリス**
  - [確] Jimmy Bogard の記事 (2018-04) ([記事](https://www.jimmybogard.com/vertical-slice-architecture/))。技術の層ではなく、機能ごとにコードをまとめ、機能の中の作りは機能ごとに違ってよい
  - [推] モジュラーモノリスは、一人の提唱者がいる言葉ではないようだ (初出を確かめられなかった)。1つのデプロイの単位のまま、モジュールの境界と公開の API をはっきりさせる。よく引かれるのは Fowler の [MonolithFirst](https://martinfowler.com/bliki/MonolithFirst.html) と Shopify の[記事](https://shopify.engineering/deconstructing-monolith-designing-software-maximizes-developer-productivity)
  - [推] Elixir では、Phoenix の contexts と Boundary がこの道具に当たる (調査1)。単一の常駐のアプリで始める BrainCase に、一番近い型

### 共通点と違い

| パターン | 依存の向き | 副作用の置き場所 | 層の数 |
|---|---|---|---|
| DDD (戦術的設計) | 決めない (層の構成と組み合わせる) | リポジトリの向こう | 決めない |
| ヘキサゴナル | 外 → 内 (ポートは内側が決める) | アダプター | 内と外の2つ |
| オニオン | 内向きだけ | 一番外の円 | 3〜4 |
| クリーン | 内向きだけ (依存の規則) | 一番外の円 | 4 (目安) |
| Functional Core, Imperative Shell | 殻 → 芯 | 殻だけ | 2 |
| 関数型のドメインモデリング | 流れは純粋、入出力は両端 | パイプラインの両端 | 決めない |
| 縦割り | 機能の間の依存を減らす | 機能ごとに決める | 機能ごとに違ってよい |
| モジュラーモノリス | モジュールの公開の API を通してだけ | モジュールの中 | 決めない |

[推] 共通の芯は「判断を入出力から切り離し、依存を安定した側へ向ける」こと。違うのは、切る軸が層か機能かと、層の数をどこまで先に決めるか。

### 2024〜2026 の流れ (意見)

- [意] モジュラーモノリスの見直し。マイクロサービスの代わりか前の段階として有効とする文献の調査がある ([arXiv 2401.11867](https://arxiv.org/abs/2401.11867))
- [意] 層を厚くすることへの批判と、原則より性質を重んじる対案 (Dan North の [CUPID](https://dannorth.net/cupid-for-joyful-coding/))。縦割りは横断の関心事 (認可など) を取りこぼしやすく、依存の逆転と組み合わせるのがよいという指摘 ([InfoQ](https://www.infoq.com/articles/skeleton-architecture))
- [意] 機能のコードが1か所にまとまる縦割りは、エージェントが読むファイルを減らせるので向く、という実践者の主張が出ている ([記事](https://dev.to/themassiveone/ai-agents-changed-my-opinion-on-vertical-slices-3k92))。比べた実験ではない

## 調査から言えること (まとめ)

1. 小さく始めるなら、1つの mix のプロジェクトで、機能ごとのモジュール (contexts の考え方) と、外部のサービスごとのモジュールに分けるのが、最も一般的である。umbrella と Ash は、今の BrainCase の段階には合わない
2. 判断と外部とのやりとりを分ける形は、Elixir では「functional core と境界」(書籍) と「判断はやることをデータで返し、行うのは別の処理」(Jido) が手本になる。工場の判断の ADR が決めた形 (判断は JSON を出し、ワークフローが操作する) と同じ考え方である
3. 外部のサービスを差し替える仕組みは、behaviour と設定 (と Mox) が主流。ただし、差し替える必要のないところにまで behaviour を作らない (まず引数で渡す)
4. エージェントが書くコードでは、決まりを文書に書くだけでなく、機械で止める流れがある (OpenAI の事例、Firezone、Jido)。Elixir での手段は、Boundary (コンパイラ)、独自の Credo のチェック、Reach などで、どれも今の品質ゲートに乗せられる。ただし、実際のプロジェクトでは、機械で確かめているのは少数である
5. プロセス (supervision tree) は実行時の性質のためだけに使い、コードの分け方とは別に設計する (公式の anti-pattern)
6. 型は推論が版ごとに強くなるので、Elixir の版を上げ続けることが品質ゲートを強くする。Dialyzer は続けてよいが、typespec を厚く書くより、境界で構造体にする設計に寄せる
7. 設計パターンは、どれも「判断を入出力から切り離し、依存を安定した側へ向ける」ことを芯にする。小さく始めるには、層の数を先に決める型 (オニオン、クリーンの4つの円) より、機能ごとのまとまり (縦割り、モジュラーモノリス) と Functional Core, Imperative Shell の組み合わせが軽い。DDD は戦略的設計 (言葉と境界) だけを先に採れる
8. 競合の Symphony も、判断する側を読むだけにして書き込みを外に出す。一方で、判断を大きな GenServer に埋め、テストのための穴とカバレッジの除外で補っている。判断を純粋なモジュールに分けるかどうかが、テストと人のレビューのしやすさを分ける

## 判断の軸の案 (叩き台)

Issue #49 の終わりの条件の1つめのための叩き台。人と相談して決める。

| 軸 | 見ること |
|---|---|
| 工場の動きに合うか | 常駐、多数の実行の見張り、実行ごとの隔離と再起動 (OTP との相性) |
| 判断と外部とのやりとりを分けられるか | 工場の判断の ADR (判断は通信しない、やることをデータで出す) と合うか |
| テストのしやすさ | 判断を、プロセスも通信もなしに `async: true` でテストできるか |
| エージェントが従いやすいか | 決まりが少なく、例があり、迷う場面が少ないか |
| 品質ゲートで確かめられるか | 決まりの一部を、コンパイラや Credo で機械的に止められるか |
| 性質ベースのテストや形式の検証をしやすいか | 判断を純粋な関数にし、状態の遷移を1か所に集めて、プロパティベーステストや形式仕様 (Alloy、TLA+ など) を当てやすくできるか。手法を採るかどうかは、この調査の外の [Issue #101](https://github.com/ohr486/BrainCase/issues/101) で決める |
| 学ぶ手間 | 新しい DSL や考え方を増やさないか。機械の確かめなどの道具が要るときは、自作 (独自の Credo のチェックなど) より既存のもの (Boundary など) を使えるか (バリュー5「作り込むより、既存のものを組み合わせ、汎用に保つ」) |
| 後から変えるコスト | Phoenix や DB を足すときに、作り直しにならないか。Elixir の型の進み方に合うか |
| 工場の守りのコードとの関係 | 守りの場所 (工場の判断の ADR) を、全体の分け方の中にどう置くか |

## 候補の案 (叩き台)

Issue #49 の終わりの条件の2つめのための叩き台。組み合わせて選ぶものもある。

| 候補 | 中身 | 調査から見た良い点 | 調査から見た気になる点 |
|---|---|---|---|
| A. 機能ごとのモジュール (contexts の考え方) と、functional core | 1つのプロジェクト。機能ごとに公開の API のモジュールを置き、判断は純粋な関数、外部とのやりとりと常駐の処理は境界の側に置く (モジュラーモノリスと Functional Core, Imperative Shell の組み合わせ) | 最も一般的で、学ぶ手間が小さい。工場の判断の ADR と同じ考え方。Phoenix を足すときもそのまま使える | 境界を守るのは、文書とレビューだけになる |
| B. A に、境界の機械の確かめを足す | A の分け方を、Boundary か独自の Credo のチェックで CI で止める | エージェントの違反を機械で止められる (OpenAI の事例、Firezone、Jido) | 依存か独自のコードが増える。境界がまだ動く今は、先回りになるおそれ |
| C. ヘキサゴナル (ポートとアダプター) を明示する | 外部とのやりとりをすべて behaviour (ポート) と実装 (アダプター) に分け、Mox でテストする | 判断のテストから通信が消える。hex.pm と Plausible の実績 | 差し替えないところにまで behaviour を作りやすい。工場の判断の ADR は、通信をワークフローに残すので、今は対象が少ない |
| D. Ash | 宣言型のフレームワークでリソースと操作を定義する | 認可や API をそろえられる | DB がない今の段階に合わない。学ぶ手間が大きい |
| E. umbrella | 機能ごとに別のアプリにする | 責務を考えさせる | 小さなチームには勧められていない。公式のガイドから章がなくなった |
| F. 層を固定する (クリーンアーキテクチャかオニオン) | 決まった数の層を置き、依存を内向きだけにする | 依存の規則がはっきりし、機械でも確かめやすい | 層と変換の型が増え、Elixir では冗長になるという意見がある。今の規模には重い |

どの候補とも組み合わせられるものとして、DDD の戦略的設計 (境界づけられたコンテキストと、用語集で言葉をそろえること) がある。BrainCase はすでに用語集を持つ。

## 付録: 書籍の一覧

将来、人が読んで調べ直すための一覧。書誌は出版社か著者の公式のページで確かめた (2026-12-30)。翔泳社のページは自動の取得を断るので、日本語訳の書誌は版元ドットコム (出版社が登録する書誌のデータベース) で確かめた。確かめられなかったものは、その旨を書いた。

### 設計パターン

| 書籍 | 著者 | 出版社と年 | ISBN-13 | 日本語訳 |
|---|---|---|---|---|
| [Domain-Driven Design](https://www.informit.com/store/domain-driven-design-tackling-complexity-in-the-heart-9780321125217) | Eric Evans | Addison-Wesley、2003 | 9780321125217 | [エリック・エヴァンスのドメイン駆動設計](https://www.hanmoto.com/bd/isbn/9784798121963) (翔泳社、2011、9784798121963) |
| [Implementing Domain-Driven Design](https://www.informit.com/store/implementing-domain-driven-design-9780321834577) | Vaughn Vernon | Addison-Wesley、2013 | 9780321834577 | [実践ドメイン駆動設計](https://www.hanmoto.com/bd/isbn/9784798131610) (翔泳社、2015、9784798131610) |
| [Domain-Driven Design Distilled](https://www.informit.com/store/domain-driven-design-distilled-9780134434421) | Vaughn Vernon | Addison-Wesley、2016 | 9780134434421 | 確かめた範囲では見当たらない |
| [Clean Architecture](https://www.informit.com/store/clean-architecture-a-craftsmans-guide-to-software-structure-9780134494166) | Robert C. Martin | Pearson、2017 | 9780134494166 | [Clean Architecture 達人に学ぶソフトウェアの構造と設計](https://www.kadokawa.co.jp/product/301806000678/) (KADOKAWA、2018、9784048930659) |
| [Domain Modeling Made Functional](https://pragprog.com/titles/swdddf/domain-modeling-made-functional/) | Scott Wlaschin | Pragmatic Bookshelf、2018 | 9781680502541 | [関数型ドメインモデリング](https://www.kadokawa.co.jp/product/302405003608/) (KADOKAWA、2024、9784048931168) |
| Hexagonal Architecture Explained ([著者の書籍の一覧](https://alistaircockburn.com/Books)) | Alistair Cockburn、Juan Manuel Garrido de Paz | Humans and Technology (書店の表記。公式のページでは確かめられなかった)、2024 (更新した版 2025) | 公式のページでは確かめられなかった | 確かめた範囲では見当たらない |
| [Patterns of Enterprise Application Architecture](https://www.informit.com/store/patterns-of-enterprise-application-architecture-9780321127426) | Martin Fowler | Addison-Wesley、2002 | 9780321127426 | [エンタープライズアプリケーションアーキテクチャパターン](https://www.hanmoto.com/bd/isbn/9784798105536) (翔泳社、2005、9784798105536) |

### Elixir

| 書籍 | 著者 | 出版社と年 | ISBN-13 | 日本語訳 |
|---|---|---|---|---|
| [Designing Elixir Systems with OTP](https://pragprog.com/titles/jgotp/designing-elixir-systems-with-otp/) | James Edward Gray II、Bruce A. Tate | Pragmatic Bookshelf、2019 | 9781680506617 | 確かめた範囲では見当たらない |
| Elixir in Action, Third Edition (Manning) | Saša Jurić | Manning、2024 (Elixir 1.15 に対応) | 9781633438514 | 確かめた範囲では見当たらない |
| [Functional Web Development with Elixir, OTP, and Phoenix](https://pragprog.com/titles/lhelph/functional-web-development-with-elixir-otp-and-phoenix/) | Lance Halvorsen | Pragmatic Bookshelf、2018 | 9781680502435 | 確かめていない |
| [Programming Phoenix 1.4](https://pragprog.com/titles/phoenix14/programming-phoenix-1-4/) | Chris McCord、Bruce Tate、José Valim | Pragmatic Bookshelf、2019 (これより新しい版は見つからなかった) | 9781680502268 | 確かめた範囲では見当たらない |
| [Programming Phoenix LiveView](https://pragprog.com/titles/liveview/programming-phoenix-liveview/) | Bruce A. Tate、Sophie DeBenedetto | Pragmatic Bookshelf、2026 | 9781680508215 | 確かめた範囲では見当たらない |
| [Ash Framework](https://pragprog.com/titles/ldash/ash-framework/) | Rebecca Le、Zach Daniel | Pragmatic Bookshelf、2025 | 9798888651520 | 確かめていない |
| [Engineering Elixir Applications](https://pragprog.com/titles/beamops/engineering-elixir-applications/) | Ellie Fairholm、Josep Giralt D'Lacoste | Pragmatic Bookshelf、2024 | 9798888650677 | 確かめていない |
| [Adopting Elixir](https://pragprog.com/titles/tvmelixir/adopting-elixir/) | Ben Marx、José Valim、Bruce Tate | Pragmatic Bookshelf、2018 | 9781680502527 | 確かめていない |
| [Concurrent Data Processing in Elixir](https://pragprog.com/titles/sgdpelixir/concurrent-data-processing-in-elixir/) | Svilen Gospodinov | Pragmatic Bookshelf、2021 | 9781680508192 | 確かめていない |
| [Building Conduit](https://leanpub.com/buildingconduit) | Ben Smith | Leanpub、2019 | なし | 確かめていない |
| [Programming Elixir ≥ 1.6](https://pragprog.com/titles/elixir16/programming-elixir-1-6/) | Dave Thomas | Pragmatic Bookshelf、2018 | 9781680502992 | [プログラミングElixir 第2版](https://www.ohmsha.co.jp/book/9784274226373/) (オーム社、2020、9784274226373) |
| [Elixir実践入門](https://gihyo.jp/book/2024/978-4-297-14014-4) (日本語で書かれた本) | 栗林健太郎ほか | 技術評論社、2024 | 9784297140144 | — |

Elixir in Action の出版社のページ (Manning) は、調べたときに応答が返らなかったので、リンクを付けていない。書誌は、検索の結果に出た Manning のページの要約と、O'Reilly のページの ISBN が一致することまでを確かめた (出版社のページを直接は読めていない)。
