#!/usr/bin/env bash
# マージされた工場の PR と人の PR の本文で埋めた結果 (mix brain_case.factory.fill_checklist) を、Issue に反映する
# (.github/workflows/factory-merged.yml から呼ぶ。#54)
# - 埋めた項目があれば、Issue の本文を、埋めた後の本文に書き換える
# - 埋めた数と残りの数を、コメントで知らせる (人の手間を数えるために残す。印は ChecklistFill.marker/0)
# - 残りがなければ、Issue を完了で閉じ、needs:checklist が付いていれば外す。残りがあれば開いたままにする (人が埋めて閉じる)
# GITHUB_TOKEN で閉じるので、issue-checklist.yml は動かない。残りがないことは、ここで確かめている
# 引数: 結果の JSON のファイル、埋めた後の本文のファイル
# 必要な環境変数: GH_TOKEN (issues: write)、GH_REPO、ISSUE_NUMBER、PR_NUMBER
set -euo pipefail

result=$1
body=$2
label="needs:checklist"

status=$(jq -r '.status' "${result}")

if [ "${status}" = "skipped" ]; then
  # つないだ番号が PR のもの (人の PR の本文の書き間違い) などで埋めないときは、警告で知らせる
  echo "::warning::埋めない: $(jq -r '.reason' "${result}")"
  exit 0
fi

case "${status}" in
  complete | incomplete) ;;
  *)
    echo "知らない結果: ${status}" >&2
    exit 1
    ;;
esac

# 本文は、ファイルで渡す (シェルの引数に本文を入れない)
# 本文を読んでから書き換えるまでの間に人が本文を直すと、その直しは消える (間は数秒なので、今は扱わない)
if [ "$(jq -r '.filled' "${result}")" -gt 0 ]; then
  gh issue edit "${ISSUE_NUMBER}" --body-file "${body}"
fi

# 同じ PR のコメントがもうあれば (ワークフローを再実行したとき)、もう一度は付けない
# (2回目は埋める項目がなく「埋めた項目: 0」になり、人の手間を数える記録が狂うため)
first_line=$(jq -r '.comment | split("\n")[0]' "${result}")
pr_line="PR #${PR_NUMBER} がマージされたので"
existing=$(gh api --paginate "repos/${GH_REPO}/issues/${ISSUE_NUMBER}/comments" \
  --jq ".[] | select(.user.login == \"github-actions[bot]\" and (.body | startswith(\"${first_line}\")) and (.body | contains(\"${pr_line}\"))) | .id")
if [ -z "${existing}" ]; then
  jq '{body: .comment}' "${result}" |
    gh api --method POST "repos/${GH_REPO}/issues/${ISSUE_NUMBER}/comments" --input - > /dev/null
else
  echo "PR #${PR_NUMBER} のコメントはもうある (付けない)"
fi

if [ "${status}" = "complete" ]; then
  read -r state has_label < <(gh api "repos/${GH_REPO}/issues/${ISSUE_NUMBER}" \
    --jq "[.state, any(.labels[]; .name == \"${label}\")] | @tsv")
  if [ "${state}" = "open" ]; then
    gh issue close "${ISSUE_NUMBER}" --reason completed
  fi
  if [ "${has_label}" = "true" ]; then
    gh issue edit "${ISSUE_NUMBER}" --remove-label "${label}"
  fi
fi

jq -r '"埋めた: \(.filled) (うち該当なし: \(.not_applicable))、残り: \(.remaining)"' "${result}"
