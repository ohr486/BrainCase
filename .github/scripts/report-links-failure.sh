#!/usr/bin/env bash
# 週に1回の `links (external)` が落ちたときに、Issue で知らせる (.github/workflows/ci.yml の report-links-failure から呼ぶ。#184)
# Issue の本文は、作業のテンプレート (templates/issue/task.yml) と同じ見出しで書く (CLI や API で作るときの決まり)
# 同じ題の Issue が開いていれば、新しく作らずにコメントを足す
# 必要な環境変数: GH_TOKEN (issues: write)、RUN_URL (落ちた実行の URL)
set -euo pipefail

title="外のサイトへのリンクのチェックが落ちた (週に1回の links (external))"

existing=$(gh issue list --state open --search "in:title \"${title}\"" --json number,title \
  --jq "map(select(.title == \"${title}\")) | .[0].number // empty")

if [ -n "${existing}" ]; then
  gh issue comment "${existing}" --body "週に1回の \`links (external)\` が、また落ちました: ${RUN_URL}"
  exit 0
fi

body=$(cat <<EOF
### 目的

週に1回の \`links (external)\` (すべての Markdown の、外のサイトへのリンク) が落ちた。本当のリンク切れか、外のサイトの一時的な失敗かを確かめて、直す。

落ちた実行: ${RUN_URL}

### 終わりの条件

- [ ] 実行のログ (ジョブのまとめ) で、落ちたリンクと、状態の番号 (404、503、時間切れなど) を確かめた
- [ ] 本当のリンク切れ (404、410 など) は、リンクを直すか消す PR を出した
- [ ] 一時的な失敗 (5xx、429、時間切れ) は、手で \`links (external)\` を動かし直して確かめた。続けて落ちるなら、リンクを直すか消すかを決めた
- [ ] 自動のアクセスを決まって断るサイト (403 など) は、手元からは通ることを確かめ、URL の1件だけを \`lychee.toml\` の除外に足す PR を出した (除外は品質ゲートを緩める変更。理由を書き、PR で人が承認する)

### 完了の定義

- [ ] 終わりの条件をすべて満たした
- [ ] テストを足すか直し、CI が通った (文書だけの変更なら、リンク切れのチェックが通った)
- [ ] 関係する文書 (docs/、brain/、CLAUDE.md) を更新した
- [ ] 新しい言葉が出てきたら、用語集に足した。意味の違う使い方を見つけたら、直した (意味を変える直しは人に確かめた)
- [ ] ADR に当たる判断があれば、ADR を書いた
- [ ] Issue や PR で決めた判断を、閉じる前に文書に移した
- [ ] 高リスクに当たる場合は、人がレビューした

### 作業者

手元のエージェント (worker:local-agent)

### 高リスクに当たるか

当たらない

### 関係する文書

- brain/policy/constraints-and-settings.md (品質: 外のリンクのチェックの見方)
- lychee.toml (除外の決まり)
EOF
)

# GITHUB_TOKEN で作った Issue では issue-check.yml が動かないので、作業者のラベルもここで付ける
# (リンクを直す作業は、人か手元のエージェントがする。本文の「作業者」とそろえる)
gh issue create --title "${title}" --label "type:task,worker:local-agent" --body "${body}"
