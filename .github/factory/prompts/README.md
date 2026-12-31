# 工場のエージェントへの指示

工場のワークフロー (`.github/workflows/factory*.yml`) が、エージェントに渡す指示である。ジョブごとに1つのファイルを置く。

| ファイル | 使うジョブ | 渡し方 |
|---|---|---|
| [implement.md](implement.md) | `implement` (Issue を実装して PR を作る) | `--append-system-prompt-file` |
| [fix.md](fix.md) | `fix` (人が PR のコメントで頼んだことを直し、同じブランチに push する。`factory-fix.yml`) | `--append-system-prompt-file` |
| [review.md](review.md) | `review` (工場の PR をレビューし、コメントを書く。`factory-review.yml`) | `--append-system-prompt-file` |

## 決まり

- 指示は日本語で書く (人がレビューしやすくするため)
- ここに置くのは、手順、書き方、してはいけないことである。何を品質とし、レビューで何を見るかは policy ([docs/policy/quality.md](../../../docs/policy/quality.md)) を正本にし、ここには写さない。AI のレビューだけで見ること (バグの見方など) は、ここに足してよい
- 実行のたびに変わる値 (Issue や PR の番号、ブランチの名前) は、ここに書かない。ワークフローが、短い指示 (`prompt`) で渡す
- 決まりを決めた Issue や PR の番号 (経緯) は、指示に書かない。エージェントの仕事には要らず、指示が長くなるため。経緯は、PR と ADR に残す ([docs/policy/quality.md の「文書の正本と記録」](../../../docs/policy/quality.md#文書の正本と記録))
- 1回の実行の上限 (ターン数、予算、時間) とモデルは、ここに書かない。[実行の上限の ADR](../../../brain/adr/2026-12-29-run-limits.md) のとおり、ワークフローに置く

## 守り

- `.github/` の下に置くのは、工場のエージェントが編集できない場所だからである (managed settings の禁止のルール。[道具の安全の ADR](../../../brain/adr/2026-12-29-tool-safety.md))。エージェントが自分への指示を書き換える道を塞ぐ
- 変えるときは、ワークフローの変更と同じく、PR で人がレビューする (constraints.md の A-2)
- ワークフローは、develop から取り出したファイルを、作業の場所の外 (`$RUNNER_TEMP`) に写してから渡す。エージェントが書いたブランチ (PR のブランチ) のファイルは読まない
- レビューのジョブは、作業の場所を develop のままにし、PR のブランチは取ってくるだけにする。取り出すと、Claude Code が PR のブランチの CLAUDE.md を指示として読み込み、レビューがレビューされる側に左右されるため
