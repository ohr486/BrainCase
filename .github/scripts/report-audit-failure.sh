#!/usr/bin/env bash
# 週に1回の `elixir / audit` が落ちたときに、Issue で知らせる (.github/workflows/elixir.yml の report-audit-failure から呼ぶ)
# Issue の本文は、作業のテンプレート (templates/issue/task.yml) と同じ見出しで書く (CLI や API で作るときの決まり)
# 同じ題の Issue が開いていれば、新しく作らずにコメントを足す
# 必要な環境変数: GH_TOKEN (issues: write)、RUN_URL (落ちた実行の URL)
set -euo pipefail

title="依存するライブラリの脆弱性か取り下げが見つかった (週に1回の elixir / audit)"

existing=$(gh issue list --state open --search "in:title \"${title}\"" --json number,title \
  --jq "map(select(.title == \"${title}\")) | .[0].number // empty")

if [ -n "${existing}" ]; then
  gh issue comment "${existing}" --body "週に1回の \`elixir / audit\` が、また落ちました: ${RUN_URL}"
  exit 0
fi

body=$(cat <<EOF
### 目的

週に1回の \`elixir / audit\` (\`mix hex.audit\`) が落ちた。依存するライブラリに、脆弱性 (Hex のセキュリティ勧告) か取り下げが見つかった。直すまで、develop と main へのすべての PR が必須のチェックで止まる。

落ちた実行: ${RUN_URL}

### 終わりの条件

- [ ] 実行のログで、どの依存の、どの勧告か取り下げかを確かめた
- [ ] 直す版に上げる PR を出した (直接の依存は Dependabot の PR があればそれを使う。間接の依存は \`mix deps.update <名前>\`)
- [ ] 直す版がないときは、無視するかを人が決めた (無視は品質ゲートを緩める変更。理由を書き、PR で人が承認する。brain/adr/2026-12-29-dependency-vulnerabilities.md)
- [ ] \`elixir / audit\` が通った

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

セキュリティに関係するもの

### 関係する文書

- brain/adr/2026-12-29-dependency-vulnerabilities.md
- docs/policy/quality.md (品質ゲート: 依存するライブラリの脆弱性)
EOF
)

# GITHUB_TOKEN で作った Issue では issue-check.yml が動かないので、作業者のラベルもここで付ける
# (依存を上げる作業は、人か手元のエージェントがする。本文の「作業者」とそろえる)
gh issue create --title "${title}" --label "type:task,worker:local-agent" --body "${body}"
