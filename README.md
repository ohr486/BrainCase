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

🚧 初期開発段階です。BrainCase 本体は Elixir で作ります ([技術スタックの ADR](brain/adr/2026-12-28-tech-stack.md))。

## 開発

BrainCase 本体の Elixir のプロジェクトは `app/` にあります。

手元では、Elixir や iex を直接動かさず、docker compose のコンテナの中で動かします。操作はリポジトリの直下の `Makefile` にまとめてあり、`make` で行います。必要なのは Docker (compose を含む) と make だけです。

```sh
make help         # 操作の一覧
make setup        # 最初に一度だけ (コンテナを作り、依存を入れる)
make iex          # iex を開く
make test         # テスト
make check        # 品質ゲート (フォーマット、警告、Credo、Dialyzer、依存の脆弱性、テストとカバレッジ)
make audit        # 依存するライブラリの脆弱性と、取り下げられた依存
make docs-check   # 文書のチェック (Markdown の書式、リンク、秘密の情報)
```

## コントリビューション

- デフォルトブランチは `develop` です
- `develop` から作業ブランチを作成し、`develop` に対して Pull Request を作成してください
- コミットメッセージは `<type>: <description>` 形式に従ってください (例: `feat: add pipeline runner`)

## ライセンス

[Apache License 2.0](LICENSE)
