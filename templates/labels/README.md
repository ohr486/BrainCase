# ラベル

工場と Issue の仕組みが使うラベル (`type:*`、`needs:*`、`factory:*`、`worker:*`) の名前、色、説明を、JSON のファイルとして置く (どのプロジェクトにも共通)。人が gh で入れる。ラベルを画面か gh で1つずつ作ると、プロジェクトごとに名前や色がずれ、作り忘れると、ワークフローのラベルの付け外しが失敗する。そのため、[templates/repo-settings/](../repo-settings/README.md) と同じく、ファイルを正本にする。

GitHub はこのファイルを自動では読まない。ファイルを変えたら、人がリポジトリのラベルも同じに直す (下の「入れ方」)。このディレクトリの変更は、人が承認する (constraints.md の S-3)。GitHub が最初から用意しているラベル (bug、enhancement、question など) は、このファイルに入れず、入れるときに消す (下の「既定のラベルを消す」。`type:bug` と `bug` のように似た名前が並ぶと、どれを使うか迷うため。BrainCase では 2026-12-31 に人が決めた。#115)。

## ファイル

| ファイル | 中身 |
|---|---|
| [labels.json](labels.json) | ラベルの一覧。1つのラベルごとに `name` (名前)、`color` (色。`#` を付けない 16 進数の6桁)、`description` (説明) を書く |

## ラベルと、付け外しするもの

ラベルの意味と、だれが付け外ししてよいかの決まりは [templates/issue/README.md](../issue/README.md) の「ラベル」が正本である。工場で、どのワークフローが、どのきっかけで付け外しするか (Issue と PR の状態の遷移) は [docs/spec/factory-states.md](../../docs/spec/factory-states.md) にある (ワークフローの名前は BrainCase での実体)。ここには写さず、概要だけを書く。

| ラベル | 何のラベルか | 付け外しするもの (BrainCase) |
|---|---|---|
| `type:feature`、`type:bug`、`type:hypothesis`、`type:task` | Issue の種類 | Issue テンプレートが付ける。`issue-check.yml` が、どのテンプレートかを見分けるのに使う |
| `needs:template` | 見出しか必須の欄が欠けている | `issue-check.yml` |
| `needs:checklist` | 完了で閉じたのに、埋めていないチェックボックスが残っている | `issue-checklist.yml` |
| `factory:ready` | エージェントが実装を始めてよい印 | 人だけが付ける。`factory.yml` が動き始めに外す |
| `factory:review` | 工場が PR を作り、レビューの途中 | `factory.yml` が付け、`factory-merged.yml` が外す |
| `factory:done` | 工場の PR がマージされた | `factory-merged.yml` が付ける |
| `factory:stopped` | 工場の実行が止まった | `factory.yml` が付ける。人が外してよい |
| `worker:factory`、`worker:local-agent`、`worker:human` | Issue の作業者 (工場、手元のエージェント、人) | Issue の本文の「作業者」の欄から、`issue-check.yml` が付け替える。`factory.yml` は、`worker:factory` のない Issue では動かない |

## 入れ方

工場と Issue の仕組みのワークフローを動かす前に入れる (ないラベルは付け外しできずに失敗する)。リポジトリの直下で、リポジトリに書き込めるアカウントで動かす (`OWNER/REPO` は対象のリポジトリ)。gh と jq が要る。gh に複数のアカウントでログインしているときは、`GH_TOKEN=$(gh auth token --user <アカウント>)` を前に付ける。

```sh
jq -c '.[]' templates/labels/labels.json | while read -r label; do
  gh label create "$(jq -r .name <<<"$label")" \
    --color "$(jq -r .color <<<"$label")" \
    --description "$(jq -r .description <<<"$label")" \
    --force --repo OWNER/REPO
done
```

`--force` を付けるので、すでにあるラベルは、色と説明をファイルの値で上書きする (名前が同じラベルが対象。Issue に付いたラベルは外れない)。ファイルにないラベルは、消さずに残る。

### 入れた後に確かめること

リポジトリのラベルが、ファイルと同じになったかを見る。何も出なければ同じである。

```sh
diff <(jq -S 'sort_by(.name)' templates/labels/labels.json) \
  <(gh label list --repo OWNER/REPO --limit 200 --json name,color,description \
    | jq -S '[.[] | select(.name | test("^(type|needs|factory|worker):"))] | sort_by(.name)')
```

### 既定のラベルを消す

GitHub がリポジトリを作ったときに用意するラベル (bug、enhancement、question など) を消す。種類は `type:*` だけで表すので使わない。Issue や PR に付いていても、ラベルを消せば外れる (Issue や PR は消えない)。消す前に、使われていないかを数える。

```sh
for name in bug documentation duplicate enhancement "good first issue" "help wanted" invalid question wontfix accessibility; do
  echo "${name}: $(gh search issues --repo OWNER/REPO --label "${name}" --include-prs --json number --jq length)"
done
```

使われていなければ消す。ないラベルは、エラーになるだけで、ほかは消える。

```sh
for name in bug documentation duplicate enhancement "good first issue" "help wanted" invalid question wontfix accessibility; do
  gh label delete "${name}" --yes --repo OWNER/REPO
done
```

## ラベルを変えるとき

- 名前を変えるときは、そのラベルを使うワークフローと Issue テンプレート、[templates/issue/README.md](../issue/README.md) と [docs/spec/factory-states.md](../../docs/spec/factory-states.md) も同じ PR で直す。`gh label create --force` は名前を変えられないので、入れる前に人が `gh label edit <古い名前> --name <新しい名前>` で付け替える (付け替えずに入れると、古い名前のラベルが残り、新しい名前のラベルが別にできる)
- 画面でラベルの色や説明を変えたら、ファイルも直す PR を出す。ファイルを正本にするので、入れ直すと画面の変更は上書きされる
- 色は、ほかのラベルと重ならないように選ぶ。一覧で並んだときに見分けられるよう、種類 (`type:*`) と工場の状態 (`factory:*`) は色の違う仲間に分け (工場の状態は青、青緑、終わったことを表す薄い緑と、止まったことを知らせる赤紫)、作業者 (`worker:*`) は誰がやるかを表すだけなので、色の付かないグレーの濃さで分ける (工場、手元のエージェント、人の順に薄くする。薄くしすぎると、`type:task` などの薄い色と見分けにくくなる)。同じ色や、ほとんど同じ色を2つのラベルに使わない。目安は、CIELAB の色差 (ΔE。2つの色の Lab の値の距離) が 20 未満の組を作らないこと (2026-12-31 に人が決めた。`type:task` と `worker:local-agent` がほぼ同じ薄い青で紛らわしかった)
