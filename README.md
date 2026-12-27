# BrainCase

BrainCase は、**Software Factory** および **Dark Software Factory** を実現するためのシステム/ツール群です。

## 概要

### Software Factory

要件定義・設計・実装・テスト・レビュー・リリース・運用 (効果の測定と、学びを次の課題に戻すことを含む) といったソフトウェア開発の工程を、AI エージェントとツールのパイプラインとして体系化・自動化し、再現性のある形でソフトウェアを生産する仕組みです。

### Dark Software Factory

消灯した無人工場 (lights-out factory) のように、人間が工程に介在せず、エージェントが自律的に開発サイクルを回し続ける状態を指します。人間の役割は、目標・制約・品質基準の設定と、結果の監督に限定されます。

BrainCase は、この 2 つを段階的に実現することを目指します。ミッション・ビジョン・バリューは [docs/policy/mvv.md](docs/policy/mvv.md) を参照してください。

## ステータス

🚧 初期開発段階です。技術スタック・構成は今後決定します。

## コントリビューション

- デフォルトブランチは `develop` です
- `develop` から作業ブランチを作成し、`develop` に対して Pull Request を作成してください
- コミットメッセージは `<type>: <description>` 形式に従ってください (例: `feat: add pipeline runner`)

## ライセンス

[Apache License 2.0](LICENSE)
