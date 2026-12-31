# ADR (設計判断の記録)

BrainCase 自身の設計判断を、背景と理由と一緒に残す。書き方 (ADR にする判断、ファイル名、状態、変えるときの決まり) は [templates/adr/README.md](../../templates/adr/README.md) にある。

- どの ADR も、PR で人が承認する
- 承認した ADR の本文は変えず、新しい ADR で置き換える
- ADR を足す PR や、状態を変える PR で、下の一覧も一緒に更新する
- ADR を決める前の調査のメモは [research/](research/) に置く (ADR ではないので、下の一覧には入れない)。ADR から根拠として参照する

## 一覧

| 日付 | タイトル | 状態 |
|---|---|---|
| 2026-12-28 | [ADR で設計判断を記録する](2026-12-28-record-architecture-decisions.md) | 承認 |
| 2026-12-28 | [L1 の仮の工場を GitHub Actions で動かす](2026-12-28-execution-platform.md) | 承認 |
| 2026-12-28 | [BrainCase 本体を Elixir で作る](2026-12-28-tech-stack.md) | 承認 |
| 2026-12-29 | [Elixir の依存するライブラリの脆弱性を、CI の mix hex.audit で止め、Dependabot の version updates で上げる](2026-12-29-dependency-vulnerabilities.md) | 承認 |
| 2026-12-29 | [工場の1回の実行の上限を、ターン数、予算、時間の3つで課し、値はワークフローに置く](2026-12-29-run-limits.md) | 承認 |
| 2026-12-29 | [L1 の工場の道具の安全を、managed settings の許可リスト、Action の許可リストと SHA の固定、認証の情報の消去で守る](2026-12-29-tool-safety.md) | 承認 |
| 2026-12-30 | [工場の判断の処理を Elixir に移し、GitHub の操作はワークフローに残す](2026-12-30-factory-decisions-in-elixir.md) | 承認 |
| 2026-12-30 | [BrainCase 本体を、機能ごとのモジュールと、純粋な関数の判断で組み立てる](2026-12-30-software-architecture.md) | 承認 |
| 2026-12-31 | [脳はリポジトリの直下の brain/ に置き、実行の記録は記録だけのブランチに置き、インフラはファイルにして PR でレビューする](2026-12-31-brain-location.md) | 提案中 |
