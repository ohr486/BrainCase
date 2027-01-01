#!/usr/bin/env bash
# 閉じた Issue のチェックボックスの検査 (mix brain_case.factory.check_checklist) の結果を見て、
# 埋めていないものがあれば Issue を開き直し、コメントと needs:checklist ラベルで知らせる
# (.github/workflows/issue-checklist.yml から呼ぶ)
# コメントは Issue ごとに1つだけ使い回す (印で前のコメントを探して書き換え、確かめるたびに増やさない)
# 引数: 結果の JSON のファイル ({"status": "skipped" | "complete" | "incomplete", "reason" か "comment"})
# 必要な環境変数: GH_TOKEN (issues: write)、GH_REPO、ISSUE_NUMBER
set -euo pipefail

result=$1
label="needs:checklist"
# app/lib/brain_case/issue_checklist.ex の marker/0 とそろえる
marker="<!-- braincase:issue-checklist-check -->"
bot="github-actions[bot]"

status=$(jq -r '.status' "${result}")

if [ "${status}" = "skipped" ]; then
  echo "見ない Issue: $(jq -r '.reason' "${result}")"
  exit 0
fi

# 前に付けたコメント (この仕組みが付けた、印で始まるもの) を探す
ids=$(gh api --paginate "repos/${GH_REPO}/issues/${ISSUE_NUMBER}/comments" \
  --jq ".[] | select(.user.login == \"${bot}\" and (.body | startswith(\"${marker}\"))) | .id")
comment_id=${ids%%$'\n'*}

# 今の状態とラベルを読む。イベントの中の値は、イベントが起きた時点のもので、
# その後に人が開き直したり、前の実行がラベルを付け外ししたりしていることがあるため
read -r state has_label < <(gh api "repos/${GH_REPO}/issues/${ISSUE_NUMBER}" \
  --jq "[.state, any(.labels[]; .name == \"${label}\")] | @tsv")

# コメントの本文は、ファイルから JSON にして送る (シェルの引数に本文を入れない)
write_comment() {
  if [ -n "${comment_id}" ]; then
    jq '{body: .comment}' "${result}" |
      gh api --method PATCH "repos/${GH_REPO}/issues/comments/${comment_id}" --input - > /dev/null
  else
    jq '{body: .comment}' "${result}" |
      gh api --method POST "repos/${GH_REPO}/issues/${ISSUE_NUMBER}/comments" --input - > /dev/null
  fi
}

case "${status}" in
  incomplete)
    # GITHUB_TOKEN で開き直すので、ワークフローはもう一度は動かない。人がもう開き直していれば、何もしない
    if [ "${state}" = "closed" ]; then
      gh issue reopen "${ISSUE_NUMBER}"
    fi
    write_comment
    if [ "${has_label}" != "true" ]; then
      gh issue edit "${ISSUE_NUMBER}" --add-label "${label}"
    fi
    echo "埋めていないチェックボックスがあるため、開き直した"
    ;;
  complete)
    # 前に知らせたことがあれば、コメントを「埋まった」に書き換える。なければ何もしない
    if [ -n "${comment_id}" ]; then
      write_comment
    fi
    if [ "${has_label}" = "true" ]; then
      gh issue edit "${ISSUE_NUMBER}" --remove-label "${label}"
    fi
    echo "すべて埋まっている"
    ;;
  *)
    echo "知らない結果: ${status}" >&2
    exit 1
    ;;
esac
