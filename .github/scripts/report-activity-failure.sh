#!/usr/bin/env bash
# 利用状況の取り込み (定期の実行) が2回続けて落ちたときに、Issue で知らせる
# (.github/workflows/activity-record.yml の report-activity-failure から呼ぶ。#179)
# - 1回目の失敗は知らせない。前の3日分を重ねて取り込むので、次の実行で埋まる
# - 2回続けて落ちたら知らせる。3回続けて落ちると、取り込めない日ができる (その前に、人が手で取り込めるようにする)
# - 知らせる Issue がもう開いていれば、回数によらず、コメントを足す
# - 定期の実行を人が手で動かし直したもの (2回目からの試み) は、動かした人が結果を見るので知らせない
# Issue の本文は、作業のテンプレート (templates/issue/task.yml) と同じ見出しで書く (CLI や API で作るときの決まり)
# 必要な環境変数: GH_TOKEN (actions: read、issues: write)、GH_REPO、RUN_ID (この実行の id)、RUN_ATTEMPT (この実行の試みの回数)、
# RUN_URL (この実行の URL)
set -euo pipefail

if [ "${RUN_ATTEMPT}" != "1" ]; then
  echo "::notice::手で動かし直した実行 (試みの ${RUN_ATTEMPT} 回目) なので、知らせない"
  exit 0
fi

title="利用状況の取り込みが続けて落ちている (activity record)"

existing=$(gh issue list --state open --search "in:title \"${title}\"" --json number,title \
  --jq "map(select(.title == \"${title}\")) | .[0].number // empty")

if [ -n "${existing}" ]; then
  gh issue comment "${existing}" --body "利用状況の取り込み (定期の実行) が、また落ちました: ${RUN_URL}"
  exit 0
fi

# この実行の前の、終わった定期の実行の結果 (この実行は、まだ終わっていないので除く)
previous=$(gh api "repos/${GH_REPO}/actions/workflows/activity-record.yml/runs?event=schedule&status=completed&per_page=5" \
  --jq "[.workflow_runs[] | select(.id != ${RUN_ID})] | .[0].conclusion // empty")

if [ "${previous}" = "success" ] || [ -z "${previous}" ]; then
  echo "::notice::1回目の失敗なので、Issue にしない (前の定期の実行: ${previous:-なし})。次の実行が前の3日分を取り込むので、成功すれば埋まる"
  exit 0
fi

body=$(cat <<EOF
### 目的

利用状況の取り込み (\`.github/workflows/activity-record.yml\` の定期の実行) が、2回以上続けて落ちた。毎日、前の3日分を重ねて取り込むので、3回続けて落ちていれば、もう取り込めない日がある (2回なら、次にもう1回落ちると、取り込めない日ができる)。原因を確かめて直し、落ちていた期間を取り込む。

落ちた実行: ${RUN_URL} (前の定期の実行も、結果が \`${previous}\` だった)

### 終わりの条件

- [ ] 落ちた実行のログで、どの step が、なぜ落ちたかを確かめた (GitHub の API の一時的な失敗か、取り込む Elixir が止めた壊れた入力か、記録のブランチに書けなかったか)
- [ ] 原因を直した (直す PR を出した。一時的な失敗で、次の実行が通ったなら、そのことを書く)
- [ ] 落ちていた期間を、手で取り込んだ (Actions の \`activity record\` を develop で手で動かし、\`from\` に最後に成功した定期の実行の日 (UTC。その実行は、その日の前の3日分を取り込んでいる)、\`to\` は空 (今日まで) にする。同じ出来事は重ねて書かない)。次の定期の実行で埋まったなら、そのことを書く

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

- templates/brain/README.md (利用状況: 取り込みが落ちたとき)
- .github/workflows/activity-record.yml
EOF
)

# GITHUB_TOKEN で作った Issue では issue-check.yml が動かないので、作業者のラベルもここで付ける
# (直す作業は、人か手元のエージェントがする。本文の「作業者」とそろえる)
gh issue create --title "${title}" --label "type:task,worker:local-agent" --body "${body}"
