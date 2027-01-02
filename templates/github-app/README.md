# 工場と記録の GitHub App

工場のエージェントが GitHub で名乗る、専用の GitHub App の作り方 (runbook) と設定の値を置く (どのプロジェクトにも共通)。記録のワークフローが記録だけのブランチに書くための App (記録の App) は、下の「[記録の App](#記録の-app)」に置く。App は人が作る。秘密鍵を作ること、シークレットに置くこと、作り直すことは、エージェントの作業にしない ([constraints.md](../../docs/policy/constraints.md) の A-4)。

工場のエージェントに専用の App を持たせる理由と、持たせる権限は、BrainCase の [実行基盤の ADR](../../brain/adr/2026-12-28-execution-platform.md) と [道具の安全の ADR](../../brain/adr/2026-12-29-tool-safety.md) で決めた。

- 権限を自分で絞れる。ワークフローの書き込み (`workflows`) を持たせないので、エージェントは `.github/workflows` を変えられない (constraints.md の A-2: CI/CD の設定の変更は人がレビューする)
- App のトークンで作ったコミットや PR では、CI (品質ゲート) が動く (既定の `GITHUB_TOKEN` では動かない)
- ワークフローは、ジョブごとに App のトークン (インストールのトークン。1時間で切れ、そのリポジトリだけに効く) を作って、エージェントに渡す

このディレクトリの変更は、人が承認する (constraints.md の S-3)。

## ファイル

| ファイル | 中身 |
|---|---|
| [factory-app.json](factory-app.json) | App の設定の値。GitHub の [App の manifest](https://docs.github.com/en/apps/sharing-github-apps/registering-a-github-app-from-a-manifest) と同じ形で書いてある。画面で作るときは、この値を見ながら入れる |
| [brain-data-app.json](brain-data-app.json) | 記録の App の設定の値 (同じ形) |

`OWNER/REPO` は、工場を動かすリポジトリに差し替える。`name` は GitHub の中で重ならない名前にする (34 文字まで)。

GitHub はこのファイルを自動では読まない。ファイルを変えたら、人が App の設定も同じに直す (App の設定の画面で直す)。

## 設定の値

| 画面の項目 | 値 | 理由 |
|---|---|---|
| GitHub App name | `<リポジトリ名>-factory` など、重ならない名前 | PR やコメントには `<名前>[bot]` と出る |
| Description | 工場のエージェントが GitHub で名乗る App | — |
| Homepage URL | リポジトリの URL | 必須の欄。外に公開するページは要らない |
| Callback URL、Setup URL | 空 | 人がログインする用途 (user access token) には使わない |
| Request user authorization (OAuth) during installation | 外す | 同上 |
| Expire user authorization tokens | チェックしたまま (既定) | GitHub の文書は、チェックしたままにすることを強く勧めている。App が人のトークン (user access token) を作らなければ、この欄は使われない |
| Webhook の Active | 外す | 工場は GitHub Actions のワークフローで起動するので、App に Webhook は要らない |
| Repository permissions: Contents | Read and write | ブランチを作り、コミットを push する |
| Repository permissions: Issues | Read and write | Issue を読み、コメントする |
| Repository permissions: Pull requests | Read and write | PR を作り、コメントする |
| Repository permissions: Metadata | Read-only | 必須 (自動で付く) |
| ほかの Repository permissions (Workflows、Actions、Administration など) | No access | Workflows を持たせると `.github/workflows` を変えられる (constraints.md の A-2)。Administration を持たせると ruleset を変えられる |
| Organization permissions、Account permissions | No access | — |
| Subscribe to events | なし | Webhook を使わない |
| Where can this GitHub App be installed? | Only on this account | ほかのアカウントに入れさせない |

## 作り方

App を作る人は、工場を動かすリポジトリの管理者にする。

### 1. App を作る

1. GitHub の右上のアイコン → Settings → Developer settings → GitHub Apps → New GitHub App を開く (組織の App にするときは、組織の Settings → Developer settings → GitHub Apps)
2. 上の「設定の値」のとおりに入れ、Create GitHub App を押す
3. App の設定の画面で、App ID と Client ID を控える (秘密ではない)

### 2. 秘密鍵を作り、シークレットに置く

1. App の設定の画面の Private keys で、Generate a private key を押す。`.pem` のファイルがダウンロードされる
2. 工場を動かすリポジトリに、工場の専用の環境 (Environment) `factory` を作る (Settings → Environments → New environment)。シークレットは、リポジトリのシークレット (Repository secrets) ではなく、この環境のシークレット (Environment secrets) に置く
   - 環境のシークレットは、`environment: factory` を書いたジョブにだけ渡る。ほかのワークフロー (CI、Issue の検査など) や、作業ブランチで動くワークフローからは使えない
   - Deployment branches and tags は Selected branches and tags にし、デフォルトブランチ (BrainCase は `develop`) だけを許す。工場は Issue のラベルで起動し、そのワークフローはデフォルトブランチで動く
   - Required reviewers と Wait timer は設定しない (工場が実行のたびに人の承認を待って止まるため。起動の承認は `factory:ready` のラベルで行う)
   - 無料のプランの private のリポジトリでは、環境のシークレットを使えない。そのときはリポジトリのシークレットに置き、使うワークフローを工場のものに限る

   gh で作るなら次のとおり (リポジトリの管理者のアカウントで。gh に複数のアカウントでログインしているときは、`GH_TOKEN=$(gh auth token --user <アカウント>)` を前に付ける)。

   ```sh
   gh api --method PUT repos/OWNER/REPO/environments/factory \
     --input - <<< '{"deployment_branch_policy":{"protected_branches":false,"custom_branch_policies":true}}'
   gh api --method POST repos/OWNER/REPO/environments/factory/deployment-branch-policies \
     -f name=develop -f type=branch
   ```

3. 環境 `factory` に、シークレットと変数を置く (Settings → Environments → factory。gh で置くなら下のとおり)。gh は、リポジトリの管理者のアカウントで動かす。gh に複数のアカウントでログインしているときは、使うアカウントを `GH_TOKEN=$(gh auth token --user <アカウント>)` で指定する (管理者でないアカウントでは `HTTP 403: Must have admin rights to Repository` になる)

   | 名前 | 種類 | 値 |
   |---|---|---|
   | `FACTORY_APP_PRIVATE_KEY` | 環境のシークレット | `.pem` のファイルの中身 |
   | `FACTORY_APP_CLIENT_ID` | 環境の変数 | App の Client ID |

   ```sh
   gh secret set FACTORY_APP_PRIVATE_KEY --repo OWNER/REPO --env factory < path/to/downloaded.pem
   gh variable set FACTORY_APP_CLIENT_ID --repo OWNER/REPO --env factory --body "<Client ID>"
   ```

4. 手元の `.pem` のファイルを消す。秘密鍵は GitHub のシークレットにだけ置く (失くしたら、新しい鍵を作ればよい)

### 3. リポジトリに入れる

1. App の設定の画面の Install App で、自分のアカウント (または組織) の Install を押す
2. Only select repositories を選び、工場を動かすリポジトリだけを選ぶ
3. 入れた後に、App に付いた権限が「設定の値」のとおりかを、リポジトリの Settings → GitHub Apps → (App) → Configure で確かめる。インストールの画面では、Contents の権限は「code」と表示される (「Read access to metadata」「Read and write access to code, issues, and pull requests」のように出る)

### 4. 記録する

App の名前、App ID、Client ID (どれも秘密ではない)、作った日、入れたリポジトリを、プロジェクトの脳に書く (BrainCase は [brain/policy/constraints-and-settings.md](../../brain/policy/constraints-and-settings.md))。秘密鍵とその中身は書かない。

## ワークフローでの使い方

工場のワークフローでは、ジョブに `environment: factory` を書き、[actions/create-github-app-token](https://github.com/actions/create-github-app-token) で、ジョブごとにインストールのトークンを作り、Claude Code の Action の `github_token` に渡す。Action はコミットの SHA で固定する (道具の安全の ADR)。

```yaml
jobs:
  factory:
    environment: factory
    steps:
      # ... (checkout など)
```

```yaml
- name: 工場の App のトークンを作る
  id: app-token
  uses: actions/create-github-app-token@<コミットの SHA> # vX.Y.Z
  with:
    client-id: ${{ vars.FACTORY_APP_CLIENT_ID }}
    private-key: ${{ secrets.FACTORY_APP_PRIVATE_KEY }}

- uses: anthropics/claude-code-action@<コミットの SHA> # vX.Y.Z
  with:
    github_token: ${{ steps.app-token.outputs.token }}
    # ... ほかの設定
```

- `create-github-app-token` は、v3 で `app-id` をやめて `client-id` を使う (2026-12-29 に v3.5.0 の action.yml で確かめた)。秘密鍵を省いて OIDC で認証する形は、組織が持つ App でしか使えない
- トークンは、ジョブが終わると取り消される (`skip-token-revoke` を有効にしない)

## 秘密鍵の作り直しと、App を消すとき

- 秘密鍵が漏れたかもしれないとき、または定期の作り直しのときは、新しい鍵を作ってシークレットを置き換え、古い鍵を App の設定の画面で消す。鍵は同時に複数持てるので、置き換えてから消せば、工場は止まらない
- App を使わなくなったら、リポジトリから外し (Settings → GitHub Apps → Uninstall)、App を消す (App の設定の画面の Advanced → Delete GitHub App)。環境 `factory` (とそのシークレットと変数) も消す

## 入れた後に確かめること

- App の権限に Workflows と Administration がないこと
- App が、工場を動かすリポジトリにだけ入っていること
- ruleset の飛ばせる人 (`bypass_actors`) に、App が入っていないこと ([templates/rulesets/](../rulesets/README.md))

## 記録の App

記録のワークフローが、記録だけのブランチ (`brain-data`) に書くための App。工場の App とは別に作る。記録のブランチの ruleset は、この App だけに、ブランチを作ることと更新することを許す ([templates/rulesets/](../rulesets/README.md) の「記録だけのブランチを守る ruleset」)。工場の App と分けるのは、工場が自分の指標を書き換えられないようにするため ([templates/brain/README.md](../brain/README.md) の「データ」)。ワークフローの `GITHUB_TOKEN` を使わない理由は、[templates/rulesets/](../rulesets/README.md) の同じ節にある。

作り方は、上の「作り方」と同じで、次だけを変える。秘密鍵の作り直しと、App を消すときも、上と同じにする (環境は `brain-data`)。

| 項目 | 値 | 理由 |
|---|---|---|
| 設定の値 | [brain-data-app.json](brain-data-app.json) | — |
| GitHub App name | `<リポジトリ名>-brain-data` など、重ならない名前 | — |
| Description | 記録のワークフローが、記録だけのブランチに書くための App | — |
| Repository permissions | Contents は Read and write、Metadata は Read-only。ほかは No access | 記録のブランチにコミットを push するだけ。記録に使う GitHub の出来事は、ワークフローの `GITHUB_TOKEN` (読むだけ) で読む |
| 環境 (Environment) | `brain-data`。工場の `factory` とは分け、デフォルトブランチだけを許す | 環境のシークレットは、その環境を書いたジョブにだけ渡る。工場のエージェントが動くジョブ (`environment: factory`) からは、この鍵を使えない |
| シークレットと変数 | 環境のシークレット `BRAIN_DATA_APP_PRIVATE_KEY` (`.pem` の中身)、環境の変数 `BRAIN_DATA_APP_CLIENT_ID` (Client ID) | — |

環境を作り、秘密鍵と Client ID を置く gh のコマンドは次のとおり (リポジトリの管理者のアカウントで。gh に複数のアカウントでログインしているときは、`GH_TOKEN=$(gh auth token --user <アカウント>)` を前に付ける)。上の「作り方」のコマンドは `factory` の名前で書いてあるので、写すときに記録の App の鍵を `factory` に置かないようにする。

```sh
gh api --method PUT repos/OWNER/REPO/environments/brain-data \
  --input - <<< '{"deployment_branch_policy":{"protected_branches":false,"custom_branch_policies":true}}'
gh api --method POST repos/OWNER/REPO/environments/brain-data/deployment-branch-policies \
  -f name=develop -f type=branch
gh secret set BRAIN_DATA_APP_PRIVATE_KEY --repo OWNER/REPO --env brain-data < path/to/downloaded.pem
gh variable set BRAIN_DATA_APP_CLIENT_ID --repo OWNER/REPO --env brain-data --body "<Client ID>"
```

環境を使えないとき (無料のプランの private のリポジトリ) は、鍵をデフォルトブランチだけに限れず、記録の App の守りが弱くなる。そのときの鍵の置き方は、使う前に人が決める。

ワークフローで使うときは、次を守る。

- `environment: brain-data` を書くのは、記録のワークフローの記録を書くジョブだけにする。工場のエージェントが動くジョブには書かない
- 記録を書くジョブは、デフォルトブランチのコードだけを動かす。PR のブランチのコードを checkout して動かさない (`pull_request_target` で PR のコードを動かすことも含む)。記録の App のトークンがあるジョブで PR のコードを動かすと、そのコードが記録を書き換えられる
- 記録を書くジョブは、デフォルトブランチで動くきっかけで動かす (`pull_request_target`、`workflow_run`、`schedule`、`issues` など)。環境の「使えるブランチ」は実行の `GITHUB_REF` に照らされ、`pull_request` のきっかけでは `refs/pull/<番号>/merge` になるので、環境に拒まれて鍵を受け取れない ([GitHub の文書](https://docs.github.com/en/actions/reference/workflows-and-actions/deployments-and-environments))。通すために、環境に `refs/pull/*/merge` を足さない。足すと、PR のコードで動くジョブに鍵が渡る
- トークンは、上の「ワークフローでの使い方」と同じく `create-github-app-token` で作る (`client-id` と `private-key` を、記録の App のものにする)

入れた後に確かめること:

- App の権限が、Contents と Metadata だけであること
- App が、記録を置くリポジトリにだけ入っていること
- 記録のブランチの ruleset の飛ばせるものが、この App だけであること ([templates/rulesets/](../rulesets/README.md) の「記録だけのブランチの ruleset を確かめる」)
