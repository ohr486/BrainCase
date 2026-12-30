# BrainCase 本体のソフトウェアアーキテクチャのための調査メモ

BrainCase 本体のソフトウェアアーキテクチャの方針 ([Issue #49](https://github.com/ohr486/BrainCase/issues/49)) を ADR で決める前に、エージェントに下調べさせた結果 (2026-12-30 時点)。いきなり方針を決めず、トレンドと事例の調査から進めることを、2026-12-30 に人が決めた。

- 事実には出典を添える。印の意味: [確] は一次の情報 (公式の文書、ソース、リポジトリのファイル) で確かめたこと、[意] はブログや講演やフォーラムの意見、[推] は調べた人の推測
- 版や製品の状態は変わりやすいので、判断に使う前に出典を確かめ直す
- 最後の「判断の軸の案」と「候補の案」は、ADR で決めるための叩き台で、まだ決めたものではない

## 前提 (今の BrainCase)

- 言語は Elixir ([技術スタックの ADR](../2026-12-28-tech-stack.md))。Phoenix は画面が要るときに使う予定で、まだ入れていない。データベースもない
- `app/lib/` は約850行で、ほとんどが Issue の仕組みのコード (Issue の本文を読んで、やることを JSON で出す)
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
- [確] Elixir と Phoenix の公式の文書には、DDD、クリーンアーキテクチャ、ヘキサゴナルを名指しした記述は見当たらなかった。[意] 「behaviour = ポート、実装 = アダプター、Mox で差し替える」が、ヘキサゴナルの Elixir 版として広く使われている

### OTP の supervision tree とコードの分け方

- [確] Elixir 公式の anti-patterns は、プロセスは実行時の性質 (並行、共有の資源、失敗の隔離) のためだけに使い、コードの整理はモジュールと関数でするとしている。判断の処理を GenServer の中に書き込むのは、これに当たる ([Process-related anti-patterns](https://elixir.hexdocs.pm/process-anti-patterns.html)、[Design-related anti-patterns](https://elixir.hexdocs.pm/design-anti-patterns.html))
- supervision tree (実行時の構造) とモジュールの境界 (コードの構造) は別の軸で、一致させる必要はない

## 調査2: 実際のプロジェクトの組み立て方

8つの公開のリポジトリを取得し、`mix.exs`、`lib/` の構成、CI、テストの設定を実際に見た (2026-12 の末のコミット)。行数は `lib/` の `.ex` の行数、`@spec` は grep で数えた目安。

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

共通する型 [確]:

- Phoenix のアプリは `lib/<app>/` (中身) と `lib/<app>_web/` (画面と API) の2つに分け、中身は機能ごと (contexts) にする。umbrella を使うものは8つの中になかった
- 外部のサービスは、サービスごとのディレクトリかモジュールに閉じ込める
- 差し替えの仕組みは、ほとんどが behaviour と設定 (Livebook は protocol)
- 常駐の処理は、OTP のプロセスか Oban のワーカーで回す

分かれているところ [確]:

- 外の切り離し方は4つの流派がある: behaviour と Mox (hex.pm、Plausible)、HTTP の層だけを差し替える (Firezone)、実行時に差し替える (Realtime、Jido)、実装を部品として並べる (Oban、Livebook)
- 境界を機械で確かめているのは2つだけで、やり方は違う (Firezone は独自の Credo のチェック、Jido は Reach)。Boundary を使うものは1つもなく、`mix xref` を CI で使うものもなかった
- 判断を純粋な処理に分けることを文書で明示しているのは Jido だけ。[推] ほかは、context の関数の中で判断と DB や HTTP の呼び出しが混ざりやすい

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

## 調査から言えること (まとめ)

1. 小さく始めるなら、1つの mix のプロジェクトで、機能ごとのモジュール (contexts の考え方) と、外部のサービスごとのモジュールに分けるのが、最も一般的である。umbrella と Ash は、今の BrainCase の段階には合わない
2. 判断と外部とのやりとりを分ける形は、Elixir では「functional core と境界」(書籍) と「判断はやることをデータで返し、行うのは別の処理」(Jido) が手本になる。工場の判断の ADR が決めた形 (判断は JSON を出し、ワークフローが操作する) と同じ考え方である
3. 外部のサービスを差し替える仕組みは、behaviour と設定 (と Mox) が主流。ただし、差し替える必要のないところにまで behaviour を作らない (まず引数で渡す)
4. エージェントが書くコードでは、決まりを文書に書くだけでなく、機械で止める流れがある (OpenAI の事例、Firezone、Jido)。Elixir での手段は、Boundary (コンパイラ)、独自の Credo のチェック、Reach などで、どれも今の品質ゲートに乗せられる。ただし、実際のプロジェクトでは、機械で確かめているのは少数である
5. プロセス (supervision tree) は実行時の性質のためだけに使い、コードの分け方とは別に設計する (公式の anti-pattern)
6. 型は推論が版ごとに強くなるので、Elixir の版を上げ続けることが品質ゲートを強くする。Dialyzer は続けてよいが、typespec を厚く書くより、境界で構造体にする設計に寄せる

## 判断の軸の案 (叩き台)

Issue #49 の終わりの条件の1つめのための叩き台。人と相談して決める。

| 軸 | 見ること |
|---|---|
| 工場の動きに合うか | 常駐、多数の実行の見張り、実行ごとの隔離と再起動 (OTP との相性) |
| 判断と外部とのやりとりを分けられるか | 工場の判断の ADR (判断は通信しない、やることをデータで出す) と合うか |
| テストのしやすさ | 判断を、プロセスも通信もなしに `async: true` でテストできるか |
| エージェントが従いやすいか | 決まりが少なく、例があり、迷う場面が少ないか |
| 品質ゲートで確かめられるか | 決まりの一部を、コンパイラや Credo で機械的に止められるか |
| 学ぶ手間と、道具の数 | 新しい DSL や依存を増やさないか (バリュー5) |
| 後から変えるコスト | Phoenix や DB を足すときに、作り直しにならないか。Elixir の型の進み方に合うか |
| 工場の守りのコードとの関係 | 守りの場所 (工場の判断の ADR) を、全体の分け方の中にどう置くか |

## 候補の案 (叩き台)

Issue #49 の終わりの条件の2つめのための叩き台。組み合わせて選ぶものもある。

| 候補 | 中身 | 調査から見た良い点 | 調査から見た気になる点 |
|---|---|---|---|
| A. 機能ごとのモジュール (contexts の考え方) と、functional core | 1つのプロジェクト。機能ごとに公開の API のモジュールを置き、判断は純粋な関数、外部とのやりとりと常駐の処理は境界の側に置く | 最も一般的で、学ぶ手間が小さい。工場の判断の ADR と同じ考え方。Phoenix を足すときもそのまま使える | 境界を守るのは、文書とレビューだけになる |
| B. A に、境界の機械の確かめを足す | A の分け方を、Boundary か独自の Credo のチェックで CI で止める | エージェントの違反を機械で止められる (OpenAI の事例、Firezone、Jido) | 依存か独自のコードが増える。境界がまだ動く今は、先回りになるおそれ |
| C. ヘキサゴナル (ポートとアダプター) を明示する | 外部とのやりとりをすべて behaviour (ポート) と実装 (アダプター) に分け、Mox でテストする | 判断のテストから通信が消える。hex.pm と Plausible の実績 | 差し替えないところにまで behaviour を作りやすい。工場の判断の ADR は、通信をワークフローに残すので、今は対象が少ない |
| D. Ash | 宣言型のフレームワークでリソースと操作を定義する | 認可や API をそろえられる | DB がない今の段階に合わない。学ぶ手間が大きい |
| E. umbrella | 機能ごとに別のアプリにする | 責務を考えさせる | 小さなチームには勧められていない。公式のガイドから章がなくなった |
