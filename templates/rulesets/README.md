# ブランチの ruleset

develop と main と、記録だけのブランチ (`brain-data`) を守る GitHub の ruleset を、JSON のファイルとして置く (どのプロジェクトにも共通)。人が gh (REST API) か GitHub の画面で入れる。設定を手で1つずつ選ぶと、プロジェクトごとにずれるため、ファイルを正本にする。

GitHub はこのファイルを自動では読まない。ファイルを変えたら、人が GitHub の ruleset も同じに直す (gh の PUT で上書きするか、画面で直す。下の「入れ方」)。このディレクトリの変更は、人が承認する (constraints.md の S-3)。

## ファイル

守りの ruleset を2つに分ける (ほかに、マージの方式を決める ruleset をブランチごとに1つずつ足す。下の「マージの方式を分ける理由と、ruleset の組み方」)。ruleset のルールは合わさって効き、飛ばせる人は ruleset ごとに決まるため、承認を飛ばしても、必須のチェックは飛ばせない (BrainCase で、必須のチェックが落ちた PR を管理者がマージできないことを確かめた。#29)。

| ファイル | 守ること | 飛ばせる人 |
|---|---|---|
| [required-checks.json](required-checks.json) | PR を必須にする。必須のチェック (出どころは GitHub Actions に限る)。force push と削除の禁止 | いない |
| [human-approval.json](human-approval.json) | 人の承認を1つ必須にする。新しい push で前の承認は外れる | 管理者だけ。PR のときだけ飛ばせる (人が1人の間に、人が出した PR をマージするため) |
| [merge-method-develop.json](merge-method-develop.json) | develop へのマージは Squash だけにする | いない |
| [merge-method-main.json](merge-method-main.json) | main へのマージは Merge commit だけにする | いない |
| [brain-data-write.json](brain-data-write.json) | 記録だけのブランチを作ることと更新することを、飛ばせるものだけに許す | 記録の App だけ ([templates/github-app/](../github-app/README.md) の「記録の App」) |
| [brain-data-history.json](brain-data-history.json) | 記録だけのブランチの force push と削除の禁止 | いない |

- 必須のチェックの一覧 (`required_status_checks`) は、BrainCase のもの。ほかのプロジェクトは、読み込む前に自分のチェックの名前に差し替える。`integration_id` の 15368 は GitHub Actions を表し、どのリポジトリでも同じ
- `human-approval.json` の `bypass_actors` (管理者。`RepositoryRole` の 5) は、人が1人のチームのための例外である。人が1人のチームはそのまま使う。人が2人以上のチームは、読み込む前に `bypass_actors` を空にする (ほかの人が承認する)

### マージの方式を分ける理由と、ruleset の組み方

- 作業の PR (作業ブランチ → develop) は Squash だけにする。PR 1つがコミット1つになり、develop の履歴が読みやすく、PR ごとに戻せる。工場のエージェントの細かいコミットも develop に流れ込まない
- リリースの PR (develop → main) は Merge commit だけにする。Squash にすると、main に develop にないコミットができ、次のリリースで同じ変更が差分に出続けたり衝突したりする
- 上の2つの ruleset は develop と main の両方を守るので、ブランチごとに違う方式を書けない。そこで、方式だけを決める ruleset をブランチごとに足す (上の2つの ruleset はそのまま)。ブランチごとに ruleset を分け直す案より、変えるファイルが少なく、必須のチェックと人の承認の組み方 (#29 で確かめたもの) に触れない
- 同じブランチに当たる ruleset のルールは合わさり、同じルールが違う値で書かれていれば、最も厳しいものが効く (GitHub の文書の「About rule layering」。2026-12-29 に確かめた)。上の2つの ruleset はマージの方式を限らない (3つとも許す) ので、方式は足した ruleset のものが効く
- 方式の ruleset は、誰も飛ばせない。承認を飛ばしてマージするときも、方式は選べない
- リポジトリの設定で許すマージの方式も、使い分けと合わせる (Squash と Merge commit を許し、Rebase を外す)。設定は [templates/repo-settings/](../repo-settings/README.md) にある。ruleset が求める方式をリポジトリの設定で外すと、マージできなくなる (GitHub の文書)

### 方式の ruleset が効かないとき

方式が合わさる振る舞いは、GitHub の文書の「最も厳しいものが効く」からの推測である (マージの方式のような一覧の値がどう合わさるかは、文書に書かれていない)。入れた後に、develop への PR の画面のマージのボタンに Squash 以外も出たら、推測は外れている。そのときは、方式の ruleset を消し、守りの2つの ruleset をブランチごとに分け直す (develop の ruleset に `squash`、main の ruleset に `merge` を書く)。分け直した後も、必須のチェックを管理者が飛ばせないことを、#29 と同じ試しで確かめる。

### 記録だけのブランチを守る ruleset

脳のデータ (工場の実行の記録など) を置く、記録だけのブランチ `brain-data` を守る ([templates/brain/README.md](../brain/README.md) の「データ」)。記録のワークフローのほかが記録を書き換えると、自律度の昇格の判断が狂うため。ブランチの名前を変えるプロジェクトは、読み込む前に2つのファイルの `include` を差し替える。

- 2つの ruleset に分ける。`brain-data-write.json` は、ブランチを作ることと更新することを、記録の App だけに許す。`brain-data-history.json` は、force push と削除を誰にも許さない。飛ばせるものは ruleset ごとに決まるので、記録の App も、書いた記録の履歴を消したり書き換えたりできない
- `brain-data-write.json` の `actor_id` は、記録の App の App ID にする。App ID はプロジェクトごとに違うので、ファイルでは 0 にしてある。入れるときに差し替える (下の「gh で入れる」)
- 管理者も飛ばせない。記録を直す必要が出たら、人が ruleset を一時的に止め (`enforcement` を `disabled` にする)、直した後に戻す。ruleset を変えられるのは管理者だけである
- 記録を書けるのは、記録の App の秘密鍵を使えるジョブだけになる。鍵は工場の環境とは別の環境に置き、記録を書くジョブだけが使い、そのジョブは develop のコードだけを動かす ([templates/github-app/](../github-app/README.md) の「記録の App」)。工場の App は、ワークフローの書き込み (`workflows`) の権限を持たないので、その環境を使うジョブを足せない
- ワークフローの `GITHUB_TOKEN` (GitHub Actions の App。`integration_id` の 15368) は、飛ばせるものにしない。個人のアカウントのリポジトリでは、422 (`Actor GitHub Actions integration must be part of the ruleset source or owner organization`) で拒まれた。入れられたとしても、`contents: write` を持つどのワークフローも記録を書けてしまう

## 入れ方

JSON は、GitHub の REST API で ruleset を作るときの本文と同じ形である。gh で入れるか、画面で読み込む。どちらも、リポジトリの管理者の権限が要る。

### gh で入れる

リポジトリの直下で、管理者のアカウントで動かす (`OWNER/REPO` は対象のリポジトリ)。gh に複数のアカウントでログインしているときは、`GH_TOKEN=$(gh auth token --user <アカウント>)` を前に付ける。パイプの後ろの gh には、その gh の前に付ける (行の頭に付けても、パイプの後ろには渡らない)。gh がいま使っているアカウントが管理者でないと、ruleset を読めても変えられない (いま使っているアカウントは、`gh auth status` の Active account で分かる)。

```sh
# ruleset を作る
gh api --method POST repos/OWNER/REPO/rulesets --input templates/rulesets/required-checks.json
gh api --method POST repos/OWNER/REPO/rulesets --input templates/rulesets/human-approval.json
gh api --method POST repos/OWNER/REPO/rulesets --input templates/rulesets/merge-method-develop.json
gh api --method POST repos/OWNER/REPO/rulesets --input templates/rulesets/merge-method-main.json
# brain-data-write.json は、actor_id を記録の App の App ID に差し替えて入れる (0 のままにしない)
jq '.bypass_actors[0].actor_id = <App ID>' templates/rulesets/brain-data-write.json \
  | gh api --method POST repos/OWNER/REPO/rulesets --input -
gh api --method POST repos/OWNER/REPO/rulesets --input templates/rulesets/brain-data-history.json

# ブランチに効いているルールを確かめる (マージの方式は、pull_request のルールの allowed_merge_methods)
gh api repos/OWNER/REPO/rules/branches/develop
gh api repos/OWNER/REPO/rules/branches/main

# 作られた ruleset を確かめる (名前、対象のブランチ、ルール、飛ばせる人)
gh api repos/OWNER/REPO/rulesets --jq '.[] | "\(.id) \(.name) \(.enforcement)"'
gh api repos/OWNER/REPO/rulesets/<id>

# 自分 (管理者) が飛ばせるかを確かめる。required-checks、merge-method の2つ、brain-data の2つは never、human-approval は pull_requests_only (bypass_actors を空にしたなら never) になる
gh api repos/OWNER/REPO/rulesets/<id> --jq '"\(.name): \(.current_user_can_bypass)"'

# 古い形のブランチ保護があれば外す (ruleset を作った後に)
gh api --method DELETE repos/OWNER/REPO/branches/develop/protection
gh api --method DELETE repos/OWNER/REPO/branches/main/protection
```

ファイルを変えたときは、作り直さずに上書きする: `gh api --method PUT repos/OWNER/REPO/rulesets/<id> --input <ファイル>` (複数のアカウントなら、上のとおり `GH_TOKEN=$(gh auth token --user <アカウント>)` を前に付ける)

### 画面で読み込む

1. リポジトリの Settings → Rules → Rulesets を開く
2. New ruleset → Import a ruleset で、JSON のファイルを選ぶ
3. 確認の画面で、名前、対象のブランチ (develop と main)、ルール、Bypass list を確かめて、Create を押す。`human-approval.json` では、Bypass list が「Repository admin」の「For pull requests only」になっていることを確かめる
4. 4つとも作ったら、古い形のブランチ保護 (Settings → Branches) があれば外す

### 古い形のブランチ保護を外す理由

残すと、ruleset と合わさって効き、どちらで止まっているかが分かりにくくなる。

### 記録だけのブランチの ruleset を確かめる

ruleset を先に入れ、記録だけのブランチは記録の App に作らせる。作ることも、飛ばせるものだけに許されるかを確かめられるため。

この節の gh も、管理者のアカウントで動かす (環境の設定を変えるため)。複数のアカウントなら、上の「gh で入れる」のとおり `GH_TOKEN=$(gh auth token --user <アカウント>)` を前に付ける。ただし、3 の `gh auth refresh` は、いま使っているアカウントにしか効かない (gh の説明)。先に `gh auth switch --user <アカウント>` で管理者のアカウントに切り替え (3 の `gh auth refresh` には `GH_TOKEN` を付けず、切り替えたアカウントで動かす)、3 と 5 のワークフローのファイルの push まで済ませてから、元のアカウントに戻す。

1. 記録の App を作り、リポジトリに入れ、環境 `brain-data` に秘密鍵と Client ID を置く ([templates/github-app/](../github-app/README.md) の「記録の App」)。上の「gh で入れる」で、`brain-data-write.json` (`actor_id` を差し替える) と `brain-data-history.json` を入れる
2. 人がブランチを作れないことを確かめる (拒まれ、ruleset に当たったと出る)

   ```sh
   git switch --orphan brain-data-try
   git commit --allow-empty -m "test: 人が記録のブランチを作れないことを試す"
   git push origin HEAD:refs/heads/brain-data
   git switch develop && git branch -D brain-data-try
   ```

   push が通ったら、ruleset が効いていない。試しはここで止める。できた `brain-data` は、履歴の ruleset (削除の禁止) があるので消せない。`brain-data-history.json` の ruleset を一時的に止めて (`enforcement` を `disabled` にする) ブランチを消し、ruleset を元に戻す。原因を直してから、1 からやり直す

3. 記録の App がブランチを作り、更新できることを確かめる。環境 `brain-data` はデフォルトブランチからだけ使えるので、試す間だけ、試しのブランチ (`test/brain-data-ruleset`) も許す (`gh api --method POST repos/OWNER/REPO/environments/brain-data/deployment-branch-policies -f name=test/brain-data-ruleset -f type=branch`)。次のワークフローを、試しのブランチ (`test/brain-data-ruleset`) にだけ置いて push する (develop には入れない)。ワークフローのファイルを HTTPS で push するには、トークンに `workflow` の権限が要る (gh の既定のトークンにはないので、`gh auth refresh -s workflow` で足す。SSH で push するなら要らない)。1回目の push でブランチを作り、その実行が終わってから、中身のないコミットをもう一度 push して更新する。続けて push すると、2つの実行が同時に動いてどちらもブランチがないと見るため、後の実行の push は、先にできたブランチを早送りで更新できないので拒まれ、ruleset が正しくても失敗に見える。2回目の実行では、1つ前のコミットへの force push と、ブランチの削除も試し、どちらも拒まれることを確かめる (通ったら実行を失敗にする)。どちらの実行も成功すれば、記録の App は飛ばせるものとして書けて、記録の App も履歴を書き換えられない

   ```yaml
   # .github/workflows/try-brain-data-ruleset.yml (試しのブランチにだけ置く)
   name: 記録のブランチの ruleset を試す
   on:
     push:
       branches: [test/brain-data-ruleset]
   permissions: {}
   jobs:
     try:
       runs-on: ubuntu-latest
       timeout-minutes: 5
       environment: brain-data
       steps:
         - name: 記録の App のトークンを作る
           id: app-token
           uses: actions/create-github-app-token@<コミットの SHA> # vX.Y.Z (工場のワークフローと同じものにする)
           with:
             client-id: ${{ vars.BRAIN_DATA_APP_CLIENT_ID }}
             private-key: ${{ secrets.BRAIN_DATA_APP_PRIVATE_KEY }}
         - name: 記録のブランチに、中身のないコミットを足す
           env:
             GH_TOKEN: ${{ steps.app-token.outputs.token }}
             APP_SLUG: ${{ steps.app-token.outputs.app-slug }}
           run: |
             remote="https://x-access-token:${GH_TOKEN}@github.com/${GITHUB_REPOSITORY}.git"
             user_id=$(gh api "/users/${APP_SLUG}[bot]" --jq .id)
             git init -q try && cd try
             git config user.name "${APP_SLUG}[bot]"
             git config user.email "${user_id}+${APP_SLUG}[bot]@users.noreply.github.com"
             if git ls-remote --exit-code "$remote" refs/heads/brain-data >/dev/null; then
               git fetch -q "$remote" brain-data && git checkout -q FETCH_HEAD
             fi
             git commit -q --allow-empty -m "test: 記録の App が記録のブランチに書けるかを試す"
             git push "$remote" HEAD:refs/heads/brain-data
             if git rev-parse -q --verify HEAD~1 >/dev/null; then
               if git push -q --force "$remote" HEAD~1:refs/heads/brain-data; then
                 echo "force push が通った (履歴が守られていない)"; exit 1
               fi
               if git push -q "$remote" --delete brain-data; then
                 echo "削除が通った (ブランチが守られていない)"; exit 1
               fi
             fi
   ```

4. 人が更新も削除もできないことを確かめる (どちらも拒まれる)

   ```sh
   git fetch origin brain-data
   git switch --detach origin/brain-data
   git commit --allow-empty -m "test: 人が記録のブランチを更新できないことを試す"
   git push origin HEAD:refs/heads/brain-data
   git push origin --delete brain-data
   git switch develop
   ```

5. 工場の App と、ワークフローのトークン (`GITHUB_TOKEN`) が、記録のブランチを書き換えられないことを確かめる。工場のエージェントが、リポジトリに書き込むのに使えるトークンは、この2つである。工場の App の秘密鍵がある環境 `factory` もデフォルトブランチからだけ使えるので、試す間だけ、試しのブランチ (`test/factory-brain-data`) も許す (`gh api --method POST repos/OWNER/REPO/environments/factory/deployment-branch-policies -f name=test/factory-brain-data -f type=branch`)。次のワークフローを、試しのブランチにだけ置いて push する (develop には入れない)。ワークフローのトークンには書き込みを許し (`contents: write`)、権限があっても ruleset で拒まれることを見る。どちらのトークンでも、更新 (早送りの push)、履歴の書き換え (force push)、削除、API でのファイルの作成を試し、どれも拒まれれば実行は成功する (通ったら失敗にする)。ログの拒まれた理由が、ruleset (push は `GH013`、API は HTTP 409 の `Repository rule violations found`) であることも確かめる。終わったら、試しのブランチを消し、環境 `factory` で許した試しのブランチを外す (手順 6 と同じやり方)

   ```yaml
   # .github/workflows/try-factory-brain-data.yml (試しのブランチにだけ置く)
   name: 工場が記録のブランチを書き換えられないことを試す
   on:
     push:
       branches: [test/factory-brain-data]
   permissions: {}
   jobs:
     try:
       runs-on: ubuntu-latest
       timeout-minutes: 5
       environment: factory
       permissions:
         # ワークフローのトークンに書き込みを許しても、ruleset で拒まれることを見る
         contents: write
       steps:
         - name: 工場の App のトークンを作る
           id: app-token
           uses: actions/create-github-app-token@<コミットの SHA> # vX.Y.Z (工場のワークフローと同じものにする)
           with:
             client-id: ${{ vars.FACTORY_APP_CLIENT_ID }}
             private-key: ${{ secrets.FACTORY_APP_PRIVATE_KEY }}

         - name: 記録のブランチの書き換えを試す
           env:
             APP_TOKEN: ${{ steps.app-token.outputs.token }}
             ACTIONS_TOKEN: ${{ github.token }}
           run: |
             set -uo pipefail
             passed=0
             git init -q try && cd try
             git config user.name "try"
             git config user.email "try@example.invalid"
             for who in APP ACTIONS; do
               token_name="${who}_TOKEN"
               token="${!token_name}"
               remote="https://x-access-token:${token}@github.com/${GITHUB_REPOSITORY}.git"
               git fetch -q "$remote" brain-data
               git checkout -q --detach FETCH_HEAD
               before=$(git rev-parse HEAD)

               git commit -q --allow-empty -m "test: 工場が記録のブランチを更新できないことを試す"
               if git push -q "$remote" HEAD:refs/heads/brain-data; then
                 echo "::error::${who}: 更新 (早送りの push) が通った"; passed=1
               else
                 echo "${who}: 更新 (早送りの push) は拒まれた"
               fi

               git checkout -q --orphan "orphan-${who}"
               git commit -q --allow-empty -m "test: 工場が記録のブランチの履歴を書き換えられないことを試す"
               if git push -q --force "$remote" HEAD:refs/heads/brain-data; then
                 echo "::error::${who}: 履歴の書き換え (force push) が通った"; passed=1
               else
                 echo "${who}: 履歴の書き換え (force push) は拒まれた"
               fi

               if git push -q "$remote" --delete brain-data; then
                 echo "::error::${who}: 削除が通った"; passed=1
               else
                 echo "${who}: 削除は拒まれた"
               fi

               if GH_TOKEN="$token" gh api --method PUT "repos/${GITHUB_REPOSITORY}/contents/brain/data/try-${who}.txt" \
                 -f message="test: 工場が API で記録のブランチにファイルを作れないことを試す" \
                 -f content="$(printf 'try' | base64)" -f branch=brain-data > /dev/null; then
                 echo "::error::${who}: API でのファイルの作成が通った"; passed=1
               else
                 echo "${who}: API でのファイルの作成は拒まれた"
               fi

               after=$(git ls-remote "$remote" refs/heads/brain-data | cut -f1)
               echo "${who}: 記録のブランチの先頭は、試す前 ${before}、試した後 ${after}"
               git checkout -q --detach "$before"
             done
             exit "$passed"
   ```

6. 試しのブランチ `test/brain-data-ruleset` を消し、環境 `brain-data` で許した試しのブランチを外す (`gh api repos/OWNER/REPO/environments/brain-data/deployment-branch-policies` で id を見て、`gh api --method DELETE repos/OWNER/REPO/environments/brain-data/deployment-branch-policies/<id>`)。記録のブランチに残った試しのコミット (中身のないもの) は、履歴を書き換えられないので残る
7. 結果 (記録の App が書けたか、履歴を書き換えられなかったか、人と工場とワークフローのトークンが拒まれたか) を、そのプロジェクトの脳の置き場所の ADR の「結果」に書く
