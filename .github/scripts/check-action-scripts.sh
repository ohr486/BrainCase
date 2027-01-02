#!/usr/bin/env bash
# .github/actions の下の Action (composite action) の run を取り出し、shellcheck で確かめる
# (.github/workflows/ci.yml の actionlint と、手元の make workflows-lint から呼ぶ。#199)
# actionlint は、ワークフローから呼ぶ Action の中の run を見ない (入力と出力だけを読む) ため
# run をスクリプトのファイルに移す形にはしない: 取り出す形なら、工場の守りの Action (factory-guard) の中身に触れずに済むため
# 指摘を無視するときは、run の中に shellcheck の disable の指示を書く (.github/actionlint.yaml は効かない。品質ゲートを緩める変更)
# 使い方: check-action-scripts.sh <yq のイメージ> <shellcheck の入った actionlint のイメージ>
# リポジトリの直下で動かす。docker が要る
set -euo pipefail

if [ "$#" -ne 2 ]; then
  echo "使い方: $0 <yq のイメージ> <actionlint のイメージ>" >&2
  exit 2
fi
yq_image=$1
actionlint_image=$2

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
# Action の名前は action.yml と action.yaml のどちらでもよい。ないほうの名前を、そのままの文字で回さない
shopt -s nullglob

yq() {
  docker run --rm -v "$PWD":/workdir "$yq_image" "$@"
}

count=0
for action in .github/actions/*/action.yml .github/actions/*/action.yaml; do
  name=$(basename "$(dirname "$action")")

  # 方言 (shellcheck の -s) を決めるため、run のある step は shell: bash に限る (今の Action はすべて bash)
  not_bash=$(yq '[.runs.steps[] | select(has("run")) | select(.shell != "bash")] | length' "$action")
  if [ "$not_bash" != "0" ]; then
    echo "::error file=${action}::shell が bash でない run の step がある (この検査は bash だけを見る)"
    exit 1
  fi

  # run と step の名前を、NUL で区切って取り出す (run の中の改行を保つため)
  yq -0 '.runs.steps[] | select(has("run")) | .run' "$action" > "$work/${name}.runs"
  yq -0 '.runs.steps[] | select(has("run")) | (.name // "(名前なし)")' "$action" > "$work/${name}.names"

  i=0
  while IFS= read -r -d '' script && IFS= read -r -d '' step <&3; do
    i=$((i + 1))
    file="${name}-${i}.sh"
    # ${{ }} の式は GitHub が動かす前に値に置き換えるので、shellcheck が読めるよう、ただの文字に置き換える
    # 中に } を含む式 (fromJSON の引数など) は置き換わらず、shellcheck が誤って指摘する (今の Action の run には式がない)
    printf '#!/usr/bin/env bash\n%s\n' "$(printf '%s' "$script" | sed 's/\${{[^}]*}}/EXPR/g')" > "$work/$file"
    echo "${file}: ${action} の run の ${i} つ目 (${step})"
    count=$((count + 1))
  done < "$work/${name}.runs" 3< "$work/${name}.names"
done

# 取り出しが黙って空になったときに、通ったと見誤らないようにする
if [ "$count" -eq 0 ]; then
  echo "::error::Action の run を1つも取り出せなかった"
  exit 1
fi

# ファイルの名前は、取り出した場所 (上の行) と突き合わせて読む
# mktemp -d のディレクトリは持ち主だけが入れる (0700)。イメージの shellcheck は別の利用者 (guest) で動くので、読めるようにする
# (Linux のランナーで、読めずに落ちた。手元の Docker Desktop は権限を読み替えるので出ない)
chmod -R a+rX "$work"
cd "$work"
docker run --rm -v "$work":/mnt -w /mnt --entrypoint shellcheck "$actionlint_image" ./*.sh
