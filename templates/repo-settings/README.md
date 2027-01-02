# リポジトリの設定

工場を動かすリポジトリの設定 (マージの方式、マージ後のブランチの削除、GitHub Actions の権限) を、JSON のファイルとして置く (どのプロジェクトにも共通)。人が gh (REST API) で入れる。設定を画面で1つずつ選ぶと、プロジェクトごとにずれ、入れたことの記録も残らないため、ファイルを正本にする。

GitHub はこのファイルを自動では読まない。ファイルを変えたら、人がリポジトリの設定も同じに直す (下の「入れ方」)。このディレクトリの変更は、人が承認する (constraints.md の S-3)。ブランチの ruleset は [templates/rulesets/](../rulesets/README.md) にある。

## ファイル

| ファイル | API | 決めること |
|---|---|---|
| [repository.json](repository.json) | `PATCH /repos/OWNER/REPO` | マージの方式 (Squash と Merge commit を許し、Rebase を外す)。Squash のコミットと Merge commit の題を PR の題にする。マージした時に作業ブランチを自動で消す |
| [actions-permissions.json](actions-permissions.json) | `PUT /repos/OWNER/REPO/actions/permissions` | 使ってよい Action を限る (`selected`)。Action をコミットの SHA で固定することを必須にする |
| [actions-selected.json](actions-selected.json) | `PUT /repos/OWNER/REPO/actions/permissions/selected-actions` | 使ってよい Action の一覧 |
| [actions-workflow.json](actions-workflow.json) | `PUT /repos/OWNER/REPO/actions/permissions/workflow` | ワークフローの `GITHUB_TOKEN` の既定の権限を読むだけにする。GitHub Actions に PR の作成と承認を許さない |

### 決めた理由

- マージの方式: 作業の PR は Squash、リリースの PR は Merge commit で入れる (理由は [templates/rulesets/](../rulesets/README.md) の「マージの方式を分ける理由と、ruleset の組み方」)。どちらでも使わない Rebase は外す。ブランチごとの方式は ruleset で守り、リポジトリの設定は、その両方を許す
- Squash のコミットの題と本文: 題は PR の題 (`PR_TITLE`) にする。既定では、コミットが1つの PR はコミットの題を使うため、develop の履歴の題が PR の題とそろわないことがある。本文は PR のコミットのメッセージ (`COMMIT_MESSAGES`。今までと同じ)
- Merge commit の題と本文: 題は PR の題 (`merge_commit_title` を `PR_TITLE`)、本文は PR の本文 (`merge_commit_message` を `PR_BODY`) にする。既定の題 (`Merge pull request #番号 from ブランチ`) は英語で type もなく、コミットメッセージの決まり (BrainCase では CLAUDE.md の「ブランチ運用」) に合わない。リリースの PR の本文 (入るものの一覧) が、main の履歴に残る
- マージ後のブランチの削除: マージした作業ブランチが残り続けないようにする。BrainCase では 2026-12-29 に人が画面で有効にしたものを、このファイルに記録した
- 使ってよい Action と SHA の固定: 外から入れる Action を、人がレビューして足したものに限り、タグの付け替えで中身が変わらないようにする (BrainCase の [道具の安全の ADR](../../brain/adr/2026-12-29-tool-safety.md) の「更新の検出」)
  - `github_owned_allowed`: GitHub の Action を許す。`actions` の組織 (`actions/checkout` など) だけでなく、`github` の組織の Action (`github/codeql-action` など) も入る
  - `verified_allowed`: Marketplace の認証された作者の Action を、まとめて許すことはしない。使う Action を1つずつ `patterns_allowed` に足す
  - `patterns_allowed`: BrainCase のワークフローが使う、GitHub 以外の Action。ほかのプロジェクトは、読み込む前に自分のワークフローが使う Action に差し替える。Action の中から呼ばれる Action (例: `anthropics/claude-code-action` が中で使う `oven-sh/setup-bun`) にも一覧が効くかは、GitHub の文書に書かれていないので、一覧に入れておく
  - 版は `@*` にして、版はワークフローの SHA の固定で決める (一覧に SHA を書くと、Dependabot が Action を上げるたびに一覧も直すことになる)
  - 同じリポジトリの中の Action (`./.github/actions/...`) は、一覧に書かなくても使える (GitHub の文書)
  - GitHub の文書は、`patterns_allowed` は public のリポジトリにだけ効くと書いている (2026-12-29 に確かめた)。private のリポジトリで使うときは、入れた後に効いているかを確かめる
- `GITHUB_TOKEN` の権限: ワークフローごとに `permissions` で要るものだけを足す。GitHub Actions に PR の承認を許すと、人の承認を求める ruleset を回り込めるため、許さない

### Action を足すとき

ワークフローに GitHub 以外の Action を足す PR では、`actions-selected.json` の一覧にも足し、マージした後に人が入れ直す。入れ直す前にワークフローを動かすと、一覧にない Action は使えずに失敗する。

## 入れ方

リポジトリの直下で、リポジトリの管理者のアカウントで動かす (`OWNER/REPO` は対象のリポジトリ)。gh に複数のアカウントでログインしているときは、`GH_TOKEN=$(gh auth token --user <アカウント>)` を前に付ける。

```sh
gh api --method PATCH repos/OWNER/REPO --input templates/repo-settings/repository.json > /dev/null
gh api --method PUT repos/OWNER/REPO/actions/permissions --input templates/repo-settings/actions-permissions.json
gh api --method PUT repos/OWNER/REPO/actions/permissions/selected-actions --input templates/repo-settings/actions-selected.json
gh api --method PUT repos/OWNER/REPO/actions/permissions/workflow --input templates/repo-settings/actions-workflow.json
```

`actions-permissions.json` を入れて `allowed_actions` が `selected` になった後に、`actions-selected.json` を入れる (`selected` のときだけ一覧が使われる)。

**Actions の設定を入れたら、すぐに CI が動くことを確かめる** (下の「入れた後に確かめること」)。必須のチェックのジョブが始まらないと、ruleset のために、直す PR も含めてどの PR もマージできなくなる。同じリポジトリの中の Action (`./.github/actions/...`) が SHA の固定から外れるかは、GitHub の文書に書かれていないので、特にここを見る。動かないときは、すぐに下の「戻し方」で戻す。

### 入れた後に確かめること

```sh
# マージの方式と、ブランチの自動の削除
gh repo view OWNER/REPO --json squashMergeAllowed,mergeCommitAllowed,rebaseMergeAllowed,deleteBranchOnMerge

# Squash のコミットと Merge commit の題と本文
gh api repos/OWNER/REPO --jq '{squash_merge_commit_title, squash_merge_commit_message, merge_commit_title, merge_commit_message}'

# GitHub Actions の権限
gh api repos/OWNER/REPO/actions/permissions
gh api repos/OWNER/REPO/actions/permissions/selected-actions
gh api repos/OWNER/REPO/actions/permissions/workflow
```

- CI が今までどおり動くこと。入れた直後に、試しの PR を出すか、develop で `ci.yml` と `elixir.yml` を手で動かす (`gh workflow run`。手で動かせないワークフローは、試しの PR で見る)。一覧に漏れた Action や、SHA で固定していない Action があると、ジョブが始まらずに失敗する
- PR の画面のマージのボタンに、develop への PR では Squash だけ、main への PR では Merge commit だけが出ること (ruleset も入れた後)。Squash 以外の方式も出たら、方式の ruleset が効いていない ([templates/rulesets/](../rulesets/README.md) の「方式の ruleset が効かないとき」)

## 戻し方

Actions の設定で CI が動かなくなったら、制限を外して元に戻す (PR を通さずに、管理者が API で直せる)。入れ方と同じく、管理者のアカウントで動かす。gh に複数のアカウントでログインしているときは、`GH_TOKEN=$(gh auth token --user <アカウント>)` を前に付ける。

```sh
gh api --method PUT repos/OWNER/REPO/actions/permissions --input - <<'JSON'
{"enabled": true, "allowed_actions": "all", "sha_pinning_required": false}
JSON
```

戻した後に原因 (一覧の漏れ、SHA で固定していない Action、同じリポジトリの中の Action の扱い) を調べ、ファイルを直す PR を出してから入れ直す。マージの方式の設定は、戻さなくても CI には影響しない。
