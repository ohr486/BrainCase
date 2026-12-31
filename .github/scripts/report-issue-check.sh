#!/usr/bin/env bash
# Issue の本文の検査 (mix brain_case.factory.check_issue) の結果を見て、コメントと needs:template ラベルを付け外しする
# 本文の「作業者」の欄から読んだ作業者のラベル (worker:*) も付け替える (#115)
# (.github/workflows/issue-check.yml から呼ぶ)。知らせるだけで、Issue は閉じない
# コメントは Issue ごとに1つだけ使い回す (印で前のコメントを探して書き換え、確かめるたびに増やさない)
# 引数: 結果の JSON のファイル ({"status": "skipped" | "complete" | "incomplete", "reason" か "comment" と "worker_label"})
# 必要な環境変数: GH_TOKEN (issues: write)、GH_REPO、ISSUE_NUMBER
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

# 今 Issue に needs:template が付いているか。イベントの中のラベルは、イベントが起きた時点のもので、
# 取り消された前の実行がその後で付け外ししていることがあるため、ここで今のラベルを読む
has_label=$(gh api "repos/${GH_REPO}/issues/${ISSUE_NUMBER}" \
  --jq "any(.labels[]; .name == \"${label}\")")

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

# 作業者のラベル (worker:*) を、本文の「作業者」の欄にそろえる (作業者は1つなので、ほかの worker:* は外す)。
# 読めなければ (null) 付け外ししない。値は Elixir が決まったラベルだけに絞っている (BrainCase.Factory.IssueCheck.Worker)
apply_worker_label() {
  local worker current
  worker=$(jq -r '.worker_label // empty' "${result}")
  if [ -z "${worker}" ]; then
    return
  fi
  current=$(gh api "repos/${GH_REPO}/issues/${ISSUE_NUMBER}" \
    --jq '[.labels[].name | select(startswith("worker:"))] | join(" ")')
  for label in ${current}; do
    if [ "${label}" != "${worker}" ]; then
      gh issue edit "${ISSUE_NUMBER}" --remove-label "${label}"
    fi
  done
  case " ${current} " in
    *" ${worker} "*) ;;
    *) gh issue edit "${ISSUE_NUMBER}" --add-label "${worker}" ;;
  esac
  echo "作業者: ${worker}"
}

case "${status}" in
  incomplete)
    write_comment
    if [ "${has_label}" != "true" ]; then
      gh issue edit "${ISSUE_NUMBER}" --add-label "${label}"
    fi
    echo "欠けを知らせた"
    ;;
  complete)
    # 欠けを知らせたことがあれば、コメントを「そろった」に書き換える。なければ何もしない
    if [ -n "${comment_id}" ]; then
      write_comment
    fi
    if [ "${has_label}" = "true" ]; then
      gh issue edit "${ISSUE_NUMBER}" --remove-label "${label}"
    fi
    echo "そろっている"
    ;;
  *)
    echo "知らない結果: ${status}" >&2
    exit 1
    ;;
esac

# 作業者のラベルは、欠けの知らせの後に付け替える (作業者のラベルがリポジトリになくて付け替えに失敗しても、
# 欠けの知らせは先に出ているようにする。失敗は実行の失敗として残る)
apply_worker_label
