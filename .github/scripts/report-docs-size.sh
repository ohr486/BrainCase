#!/usr/bin/env bash
# 正本の文書の大きさと、経緯の印の数を、Markdown で出す (.github/workflows/ci.yml の docs size から呼ぶ)
# 正本と記録の分け方は docs/policy/quality.md の「文書の正本と記録」
# 知らせるだけで、止めない。起動のたびに読む文書の上限は、app/ の Elixir (mix brain_case.docs.check_preloaded_size) が確かめて止める。
# 数え方 (字数、取り込む行) を変えるときは、そちらとそろえる
# 引数: 比べる元のコミット (省略すると、増減を出さない)
set -euo pipefail
export LC_ALL=C.UTF-8

base=${1:-}

# 記録 (経緯を書く文書) の場所。ほかの Markdown は、すべて正本として数える (新しい文書は、まず正本とみなす)
records='^(brain/adr/|brain/policy/draft/|brain/data/)'

# 経緯の印
# - 日付: ADR のファイル名 (2026-12-31-brain-location など) は数えない
# - 番号: Issue と PR の番号 (#数字)
# - 人が決めた: 「人が決めた」「人が確かめた」
date_re='[0-9]{4}-[0-9]{2}-[0-9]{2}([^-0-9A-Za-z]|$)'
number_re='#[0-9]+'
human_re='人が(決め|確かめ)た'

# 正本のファイルの一覧。$1 が空なら作業の場所、空でなければそのコミット
canonical_files() {
  if [ -z "$1" ]; then
    git ls-files -- '*.md'
  else
    git ls-tree -r --name-only "$1"
  fi | grep -E '\.md$' | grep -vE "$records" || true
}

# ファイルの中身。$2 が空なら作業の場所、空でなければそのコミット
content() {
  if [ -z "$2" ]; then cat -- "$1"; else git show "$2:$1"; fi
}

chars() { content "$1" "$2" | wc -m | tr -d ' '; }

count() { { content "$2" "" | grep -oE "$1" || true; } | wc -l | tr -d ' '; }

# 起動のたびに読む文書: CLAUDE.md と、その中の `@パス` の行で取り込むファイル
preloaded_chars() {
  local ref=$1 total=0 f n
  for f in CLAUDE.md $(content CLAUDE.md "$ref" | sed -nE 's/^@([^[:space:]]+)$/\1/p'); do
    # 取り込むファイルがなければ 0 として数える
    n=$(chars "$f" "$ref" 2>/dev/null) || n=0
    total=$((total + n))
  done
  echo "$total"
}

signed() { if [ "$1" -gt 0 ]; then echo "+$1"; else echo "$1"; fi; }

now_list=$(canonical_files "")
base_list=""
[ -n "$base" ] && base_list=$(canonical_files "$base")

rows=""
changed=""
total_now=0
total_base=0
while IFS= read -r f; do
  [ -z "$f" ] && continue
  if grep -qxF -- "$f" <<< "$now_list"; then
    n=$(chars "$f" "")
    shown=$n
    total_now=$((total_now + n))
    marks="$(count "$date_re" "$f") | $(count "$number_re" "$f") | $(count "$human_re" "$f")"
  else
    n=0
    shown="—"
    marks="— | — | —"
  fi
  if [ -z "$base" ]; then
    delta="—"
  elif ! grep -qxF -- "$f" <<< "$base_list"; then
    delta="新しい"
  else
    b=$(chars "$f" "$base")
    total_base=$((total_base + b))
    if grep -qxF -- "$f" <<< "$now_list"; then delta=$(signed $((n - b))); else delta="消した"; fi
  fi
  row="| \`$f\` | $shown | $delta | $marks |"
  rows+="$n"$'\t'"$row"$'\n'
  case "$delta" in "—" | 0) ;; *) changed+="$n"$'\t'"$row"$'\n' ;; esac
done < <(printf '%s\n%s\n' "$now_list" "$base_list" | sort -u)

header=$'| ファイル | 字数 | 増減 | 日付 | 番号 | 人が決めた |\n|---|---:|---:|---:|---:|---:|'
table() { printf '%s\n' "$header"; printf '%s' "$1" | sort -t$'\t' -k1,1nr | cut -f2-; }

preloaded_now=$(preloaded_chars "")
echo "## 正本の文書の大きさ"
echo
echo "この表は知らせるだけで、マージは止めない (docs/policy/quality.md の「文書の正本と記録」)。起動のたびに読む文書の上限は、このジョブの後の確かめで止める。記録 (\`brain/adr/\`、\`brain/policy/draft/\`、\`brain/data/\`) は数えない。経緯の印は、日付、Issue と PR の番号 (\`#数字\`)、「人が決めた」「人が確かめた」の数。"
echo
if [ -n "$base" ]; then
  preloaded_base=$(preloaded_chars "$base")
  echo "- 起動のたびに読む文書 (CLAUDE.md と、取り込むファイル): ${preloaded_now} 字 ($(signed $((preloaded_now - preloaded_base))))"
  echo "- 正本の合計: ${total_now} 字 ($(signed $((total_now - total_base))))"
else
  echo "- 起動のたびに読む文書 (CLAUDE.md と、取り込むファイル): ${preloaded_now} 字"
  echo "- 正本の合計: ${total_now} 字"
fi
echo
if [ -n "$base" ]; then
  echo "### 変えた正本"
  echo
  if [ -n "$changed" ]; then table "$changed"; else echo "なし"; fi
  echo
fi
echo "<details><summary>すべての正本</summary>"
echo
table "$rows"
echo
echo "</details>"
