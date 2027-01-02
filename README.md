# BrainCase

BrainCase は、**Software Factory** および **Dark Software Factory** を実現するためのシステム/ツール群です。

## 概要

### Software Factory

要件定義・設計・実装・テスト・レビュー・リリース・運用 (効果の測定と、学びを次の課題に戻すことを含む) といったソフトウェア開発の工程を、AI エージェントとツールのパイプラインとして体系化・自動化し、再現性のある形でソフトウェアを生産する仕組みです。

### Dark Software Factory

消灯した無人工場 (lights-out factory) のように、人間が工程に介在せず、エージェントが自律的に開発サイクルを回し続ける状態を指します。人間の役割は、目標・制約・品質基準の設定と、結果の監督に限定されます。

BrainCase は、この 2 つを段階的に実現することを目指します。ミッション・ビジョン・バリューは [brain/policy/mvv.md](brain/policy/mvv.md) を参照してください。

## 対象

新しく開発を始める少人数のチーム (エンジニアを最低1人含む) が、調査からリリース、測定、学びまでのサイクルを回し続けるために使うことを想定しています。詳しくは [brain/policy/persona.md](brain/policy/persona.md) を参照してください。

次のような使い方は対象外です。

- エンジニアが1人もいないチームでの利用
- AI に任せず、すべてを人が細かく管理したい場合
- サイクルを回す必要のない、一度きりの作業 (単発のスクリプトなど)
- コード補完や PR の作成など、実装の補助だけを求める場合

## ステータス

🚧 初期段階です。BrainCase 自身を、BrainCase の仮の工場で作りながら育てています。

- 自律度は L1 です (2026-12-31 から)。人が Issue を書きます。工場 (GitHub Actions のワークフローで AI エージェントを動かす仕組み) に任せる Issue では、工場が実装して PR を作り、人がレビューしてマージします。工場に任せない Issue は、人か、人が手元で動かすエージェントが作業します。自律度の段階と、上げる条件は [docs/policy/autonomy.md](docs/policy/autonomy.md) にあります
- 工場が扱う Issue と PR の流れは [docs/spec/factory-states.md](docs/spec/factory-states.md) にあります
- マイルストーンと、今どこまで進んでいるかは [brain/plan/roadmap.md](brain/plan/roadmap.md) にあります
- BrainCase 本体は Elixir で作ります ([技術スタックの ADR](brain/adr/2026-12-28-tech-stack.md))

## 文書の地図

判断の基準、仕様、計画は、リポジトリの中の文書が正本です。何を読むかは [CLAUDE.md](CLAUDE.md) (人とエージェントのための開発ガイド) にまとめてあります。ディレクトリの一覧も CLAUDE.md の「[現状](CLAUDE.md#現状)」にあります。

大きくは、`brain/` が BrainCase というプロダクト自身の知識 (脳) です。BrainCase を使うどのプロジェクトにも共通のもの (ケース) は、`brain/` の外の `docs/`、`templates/` と、工場の仕組みに置きます。

- `brain/`: 脳。プロダクトの policy は [brain/policy/](brain/policy/)、計画は [brain/plan/](brain/plan/)、設計の判断の記録 (ADR) は [brain/adr/](brain/adr/)
- `docs/`: ケースのうち、どのプロジェクトにも共通の判断の基準 ([docs/policy/](docs/policy/)) と仕様 ([docs/spec/](docs/spec/))
- `templates/`: ケースのうち、どのプロジェクトにも共通のテンプレートと設定 (Issue テンプレート、ruleset、ADR の書き方など)
- `.github/`: 工場のワークフローと、工場のエージェントへの指示 ([.github/factory/prompts/](.github/factory/prompts/README.md))、CI、Issue テンプレートの写し。工場のワークフローは、ケースの仕組みの、BrainCase での実体です
- `app/`: BrainCase 本体の Elixir のプロジェクト

「ケース」「脳」「工場」など、このリポジトリで使う言葉の意味は、[用語集](docs/spec/glossary.md) にあります。

## 開発

BrainCase 本体の Elixir のプロジェクトは `app/` にあります。

手元では、Elixir や iex を直接動かさず、docker compose のコンテナの中で動かします。操作はリポジトリの直下の `Makefile` にまとめてあり、`make` で行います。必要なのは Docker (compose を含む) と make だけです (マージ済みの手元のブランチを消す `make prune-branches` だけは gh も要ります)。よく使う操作は次のとおりです。すべての操作は `make help` で出ます。

```sh
make help           # 操作の一覧
make setup          # 最初に一度だけ (コンテナを作り、依存を入れる)
make iex            # iex を開く
make test           # テスト
make format         # コードの書式を直す
make check          # CI と同じ品質ゲート (format、警告、credo、dialyzer、依存の脆弱性、テストとカバレッジ)
make audit          # 依存するライブラリの脆弱性と、取り下げられた依存
make docs-check     # 文書のチェック (Markdown の書式、リポジトリの中のリンク、秘密の情報)
make version        # BrainCase の版を出す
make count-records FROM=2027-01-01T00:00:00Z TO=2027-02-01T00:00:00Z
                    # 工場の実行の記録を数える (期間は UTC)
make count-activity FROM=2027-01-01T00:00:00Z TO=2027-02-01T00:00:00Z
                    # 利用状況を数える (期間は UTC)
make prune-branches # マージ済みの手元の作業ブランチを消す (gh が要る)
make clean          # コンテナと、依存とビルドの結果を消す (次は make setup から)
```

PR を出す前に、`make check` と `make docs-check` を通してください。

## コントリビューション

### Issue

- Issue は、テンプレートから作ってください。白紙の Issue は作らず、質問や相談は [Discussions](https://github.com/ohr486/BrainCase/discussions) に書いてください
- どのテンプレートにも、誰が作業するか (作業者: 工場、手元のエージェント、人) の欄があります。工場に実装を任せる印の `factory:ready` ラベルは、人が中身を確かめてから付けます
- 決まりの詳細 (必須の欄、作業者の選び方、ラベル、完了の条件) は [templates/issue/README.md](templates/issue/README.md) にあります

### ブランチと PR

- デフォルトブランチは `develop`、リリースのブランチは `main` です
- `develop` から作業ブランチを作り、`develop` に対して Pull Request を作ってください
- `develop` と `main` は ruleset で守っています。マージには PR と、必須のチェックが通ることと、人の承認が要ります。人が1人の間は、その人が管理者として承認だけを飛ばしてマージします (必須のチェックは、管理者でも飛ばせません)
- PR をマージするのは人です。エージェントはマージしません
- `brain-data` は、工場の実行の記録を置く、記録だけのブランチです。PR を出さず、push もしません
- 詳しくは [CLAUDE.md の「ブランチ運用」](CLAUDE.md#ブランチ運用) にあります

### コミットメッセージと PR のタイトル

作業ブランチのコミットメッセージと PR のタイトルは、`<type>: <description>` の形で、description を日本語で書きます。type は `feat`、`fix`、`refactor`、`docs`、`test`、`chore`、`perf`、`ci` のどれかです。リリースの PR のタイトルは、`chore: 2027-01-02 のリリース` のように、マージする日を入れます。決まりは [CLAUDE.md の「ブランチ運用」](CLAUDE.md#ブランチ運用) にあります。例:

```text
docs: 用語集に、記録だけのブランチと工場の実行の記録を足す
feat: 工場の実行の記録を数える Mix のタスクを置く
```

## ライセンス

[Apache License 2.0](LICENSE)
