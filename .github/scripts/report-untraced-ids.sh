#!/usr/bin/env bash
# 正本の文書で、出どころ (番号を定義した文書) が同じ行に書いていない番号を、Markdown で出す (.github/workflows/ci.yml の docs size から呼ぶ)
# 決まりは docs/policy/quality.md の「文書の正本と記録」。番号の中身の言葉が添えてあるかは、機械では見ず、人のレビューで見る
# 知らせるだけで、止めない。必須のチェックにするときは、テストできる形 (app/ の Elixir) に移す
set -euo pipefail
export LC_ALL=C.UTF-8

# 記録 (経緯を書く文書) の場所。report-docs-size.sh と同じ
records='^(brain/adr/|brain/policy/draft/|brain/data/)'

files=$(git ls-files -- '*.md' | grep -vE "$records" || true)

# 1つの種類の番号を探し、表の行を出す
# 引数: 種類の名前、番号の形、同じ行に要る文字 (空なら、どこに書いても知らせる)、見ない文書 (番号を定義した文書)
check() {
  local kind=$1 id_re=$2 source_re=$3 skip_re=$4 f hit line text ids
  while IFS= read -r f; do
    [ -z "$f" ] && continue
    [[ $f =~ $skip_re ]] && continue
    while IFS= read -r hit; do
      line=${hit%%:*}
      text=${hit#*:}
      if [ -n "$source_re" ] && grep -qE "$source_re" <<<"$text"; then
        continue
      fi
      # 区切りの文字を2つにしてから取り出す (「A-10、S-4」の「、」を、前の番号の後ろと次の番号の前の両方に使うため)。
      # 取り出したら区切りの文字を外し、重ならないように並べる
      ids=$(sed -E 's/([^A-Za-z0-9_-])/\1\1/g' <<<"$text" | grep -oE "$id_re" | sed -E 's/^[^A-Za-z]+//; s/[^0-9A-Za-z]+$//; s/ +/ /g' | sort -u | paste -sd, - | sed 's/,/、/g')
      echo "| \`$f:$line\` | $kind | $ids |"
    done < <(grep -nE "$id_re" -- "$f" || true)
  done <<<"$files"
}

# 番号の前後に英数字か - が続くもの (SHA-256、F1-score など) は、番号とみなさない
before='(^|[^A-Za-z0-9_-])'
after='([^0-9A-Za-z-]|$)'
rows=$(
  check '制約' "${before}[AS]-[0-9]+${after}" 'constraints\.md' '^docs/policy/constraints\.md$'
  check '機能' "${before}F[0-9]+[ab]?${after}" 'positioning' '^brain/policy/positioning\.md$'
  # 今はやらない領域の番号 (N1b など) は、roadmap.md 自身が定義する
  check '領域' "${before}N[0-9]+[ab]?${after}" 'non-goals' '^brain/(policy/non-goals|plan/roadmap)\.md$'
  # Issue の中の作業の段階。計画 (roadmap.md) が Issue との対応を示すところだけで使う
  check 'Issue の作業の段階' 'Step +[0-9]+' '' '^brain/plan/roadmap\.md$'
)

echo "## 出どころの書いていない番号"
echo
echo "番号を定義した文書の名前かリンクが、同じ行にないもの (決まりは docs/policy/quality.md の「文書の正本と記録」)。知らせるだけで、止めない。"
echo
if [ -z "$rows" ]; then
  echo "見つからなかった。"
  exit 0
fi
echo "$(grep -c '^|' <<<"$rows") 行"
echo
echo "| 場所 | 種類 | 番号 |"
echo "|---|---|---|"
echo "$rows"
