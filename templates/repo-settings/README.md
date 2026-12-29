# リポジトリの設定

工場を動かすリポジトリの設定 (マージの方式、マージ後のブランチの削除、GitHub Actions の権限) を、JSON のファイルとして置く (全チームに共通)。人が gh (REST API) で入れる。設定を画面で1つずつ選ぶと、チームごとにずれ、入れたことの記録も残らないため、ファイルを正本にする。

GitHub はこのファイルを自動では読まない。ファイルを変えたら、人がリポジトリの設定も同じに直す (下の「入れ方」)。このディレクトリの変更は、人が承認する (constraints.md の S-3)。ブランチの ruleset は [templates/rulesets/](../rulesets/README.md) にある。

## ファイル

| ファイル | API | 決めること |
|---|---|---|
| [repository.json](repository.json) | `PATCH /repos/OWNER/REPO` | マージの方式 (Squash と Merge commit を許し、Rebase を外す)。マージした時に作業ブランチを自動で消す |
| [actions-permissions.json](actions-permissions.json) | `PUT /repos/OWNER/REPO/actions/permissions` | 使ってよい Action を限る (`selected`)。Action をコミットの SHA で固定することを必須にする |
| [actions-selected.json](actions-selected.json) | `PUT /repos/OWNER/REPO/actions/permissions/selected-actions` | 使ってよい Action の一覧 |
| [actions-workflow.json](actions-workflow.json) | `PUT /repos/OWNER/REPO/actions/permissions/workflow` | ワークフローの `GITHUB_TOKEN` の既定の権限を読むだけにする。GitHub Actions に PR の作成と承認を許さない |

### 決めた理由

- マージの方式: 作業の PR は Squash、リリースの PR は Merge commit で入れる (理由は [templates/rulesets/](../rulesets/README.md) の「マージの方式を分ける理由と、ruleset の組み方」)。どちらでも使わない Rebase は外す。ブランチごとの方式は ruleset で守り、リポジトリの設定は、その両方を許す
- マージ後のブランチの削除: マージした作業ブランチが残り続けないようにする。BrainCase では 2026-12-29 に人が画面で有効にしたものを、このファイルに記録した
- 使ってよい Action と SHA の固定: 外から入れる Action を、人がレビューして足したものに限り、タグの付け替えで中身が変わらないようにする (BrainCase の [道具の安全の ADR](../../docs/adr/2026-12-29-tool-safety.md) の「更新の検出」)
  - `github_owned_allowed`: GitHub の Action (`actions/*` など) を許す
  - `verified_allowed`: Marketplace の認証された作者の Action を、まとめて許すことはしない。使う Action を1つずつ `patterns_allowed` に足す
  - `patterns_allowed`: BrainCase のワークフローが使う、GitHub 以外の Action。ほかのチームは、読み込む前に自分のワークフローが使う Action に差し替える。Action の中から呼ばれる Action (例: `anthropics/claude-code-action` が中で使う `oven-sh/setup-bun`) にも一覧が効くかは、GitHub の文書に書かれていないので、一覧に入れておく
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

### 入れた後に確かめること

```sh
# マージの方式と、ブランチの自動の削除
gh repo view OWNER/REPO --json squashMergeAllowed,mergeCommitAllowed,rebaseMergeAllowed,deleteBranchOnMerge

# GitHub Actions の権限
gh api repos/OWNER/REPO/actions/permissions
gh api repos/OWNER/REPO/actions/permissions/selected-actions
gh api repos/OWNER/REPO/actions/permissions/workflow
```

- 次の PR の CI が、今までどおり動くこと (一覧に漏れた Action や、SHA で固定していない Action があると、ジョブが始まらずに失敗する)
- PR の画面のマージのボタンに、develop への PR では Squash だけ、main への PR では Merge commit だけが出ること (ruleset も入れた後)
