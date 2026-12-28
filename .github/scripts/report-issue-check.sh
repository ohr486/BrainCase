#!/usr/bin/env bash
# Issue の本文の検査 (mix brain_case.check_issue) の結果を見て、コメントと needs:template ラベルを付け外しする
# (.github/workflows/issue-check.yml から呼ぶ)。知らせるだけで、Issue は閉じない
# コメントは Issue ごとに1つだけ使い回す (印で前のコメントを探して書き換え、確かめるたびに増やさない)
# 引数: 結果の JSON のファイル ({"status": "skipped" | "complete" | "incomplete", "reason" か "comment"})
# 必要な環境変数: GH_TOKEN (issues: write)、GH_REPO、ISSUE_NUMBER、
#   HAS_LABEL (Issue にもう needs:template が付いているか。true か false)
set -euo pipefail

result=$1
label="needs:template"
# app/lib/brain_case/issue_check/comment.ex の marker/0 とそろえる
marker="<!-- braincase:issue-template-check -->"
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
    write_comment
    if [ "${HAS_LABEL}" != "true" ]; then
      gh issue edit "${ISSUE_NUMBER}" --add-label "${label}"
    fi
    echo "欠けを知らせた"
    ;;
  complete)
    # 欠けを知らせたことがあれば、コメントを「そろった」に書き換える。なければ何もしない
    if [ -n "${comment_id}" ]; then
      write_comment
    fi
    if [ "${HAS_LABEL}" = "true" ]; then
      gh issue edit "${ISSUE_NUMBER}" --remove-label "${label}"
    fi
    echo "そろっている"
    ;;
  *)
    echo "知らない結果: ${status}" >&2
    exit 1
    ;;
esac
