# CLAUDE.md

## プロジェクト概要

BrainCase は、**Software Factory** および **Dark Software Factory** を実現するためのシステム/ツール群である。

- **Software Factory**: 要件定義・設計・実装・テスト・レビュー・リリースといったソフトウェア開発の工程を、AI エージェントとツールのパイプラインとして体系化・自動化し、再現性のある形でソフトウェアを生産する仕組み。
- **Dark Software Factory**: 消灯した無人工場 (lights-out factory) のように、人間が工程に介在せず、エージェントが自律的に開発サイクルを回し続ける状態。人間は目標・制約・品質基準の設定と、結果の監督に役割を限定する。

本リポジトリのコード・ツールは、この 2 つを段階的に実現することを目的とする。

## 現状

- 初期段階。技術スタック・ディレクトリ構成は未確定
- 構成が決まり次第、このファイルにビルド・テスト・実行方法を追記する

## ブランチ運用

- デフォルトブランチ: `develop`
- リリースブランチ: `main`
- `develop` / `main` ともにブランチ保護あり (PR 経由のマージ必須、force push・削除禁止)
- 作業は `develop` から作業ブランチを切り、`develop` へ PR を出す
- コミットメッセージは `<type>: <description>` 形式 (feat, fix, refactor, docs, test, chore, perf, ci)

## ライセンス

Apache License 2.0
