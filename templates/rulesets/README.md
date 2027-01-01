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
| [brain-data-write.json](brain-data-write.json) | 記録だけのブランチを作ることと更新することを、飛ばせるものだけに許す | GitHub Actions (`GITHUB_TOKEN` で動くワークフロー) だけ |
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

- 2つの ruleset に分ける。`brain-data-write.json` は、ブランチを作ることと更新することを、GitHub Actions (`integration_id` の 15368) だけに許す。`brain-data-history.json` は、force push と削除を誰にも許さない。飛ばせるものは ruleset ごとに決まるので、記録のワークフローも、書いた記録の履歴を消したり書き換えたりできない
- 管理者も飛ばせない。記録を直す必要が出たら、人が ruleset を一時的に止め (`enforcement` を `disabled` にする)、直した後に戻す。ruleset を変えられるのは管理者だけである
- GitHub Actions を飛ばせるものにすると、`GITHUB_TOKEN` に `contents: write` を持つワークフローは、どれも記録のブランチに書ける。そのため、次を守る
  - `GITHUB_TOKEN` の既定の権限は、読むだけにする ([templates/repo-settings/](../repo-settings/README.md))。`contents: write` は、記録のワークフローの記録を書くジョブにだけ付ける。工場のエージェントが動くジョブには付けない
  - 記録を書くジョブは、develop のコードだけを動かす。PR のブランチのコードを checkout して動かさない (`pull_request_target` で PR のコードを動かすことも含む)。工場の App は、ワークフローが呼ぶスクリプトや `app/` のコードを作業ブランチで変えられるので、それを `contents: write` のトークンで動かすと、記録を書き換えられる
  - 工場の GitHub App に、ワークフローの書き込み (`workflows`) の権限を持たせない ([templates/github-app/](../github-app/README.md))。持たせると、`contents: write` を持つワークフローを作業ブランチに足し、push で動かして記録を書ける
  - fork からの PR で動くワークフローは、`GITHUB_TOKEN` が読むだけになるので書けない
- GitHub Actions の App を飛ばせるものに入れられるかは、GitHub の文書に書かれていない。入れた後に、下の「記録だけのブランチの ruleset を確かめる」で試す。入れられなければ、脳の置き場所の ADR に書いた別の道 (記録だけを書く別の GitHub App か、公開の出来事から記録を作り直して食い違いを見つける仕組み) から選ぶ

## 入れ方

JSON は、GitHub の REST API で ruleset を作るときの本文と同じ形である。gh で入れるか、画面で読み込む。どちらも、リポジトリの管理者の権限が要る。

### gh で入れる

リポジトリの直下で、管理者のアカウントで動かす (`OWNER/REPO` は対象のリポジトリ)。

```sh
# ruleset を作る
gh api --method POST repos/OWNER/REPO/rulesets --input templates/rulesets/required-checks.json
gh api --method POST repos/OWNER/REPO/rulesets --input templates/rulesets/human-approval.json
gh api --method POST repos/OWNER/REPO/rulesets --input templates/rulesets/merge-method-develop.json
gh api --method POST repos/OWNER/REPO/rulesets --input templates/rulesets/merge-method-main.json
gh api --method POST repos/OWNER/REPO/rulesets --input templates/rulesets/brain-data-write.json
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

ファイルを変えたときは、作り直さずに上書きする: `gh api --method PUT repos/OWNER/REPO/rulesets/<id> --input <ファイル>`

### 画面で読み込む

1. リポジトリの Settings → Rules → Rulesets を開く
2. New ruleset → Import a ruleset で、JSON のファイルを選ぶ
3. 確認の画面で、名前、対象のブランチ (develop と main)、ルール、Bypass list を確かめて、Create を押す。`human-approval.json` では、Bypass list が「Repository admin」の「For pull requests only」になっていることを確かめる
4. 4つとも作ったら、古い形のブランチ保護 (Settings → Branches) があれば外す

### 古い形のブランチ保護を外す理由

残すと、ruleset と合わさって効き、どちらで止まっているかが分かりにくくなる。

### 記録だけのブランチの ruleset を確かめる

ruleset を先に入れ、記録だけのブランチは GitHub Actions に作らせる。作ることも、飛ばせるものだけに許されるかを確かめられるため。

1. 上の「gh で入れる」で、`brain-data-write.json` と `brain-data-history.json` を入れる。`brain-data-write.json` が 422 などで拒まれたら、GitHub Actions を飛ばせるものに入れられない
2. 人がブランチを作れないことを確かめる (拒まれ、ruleset に当たったと出る)

   ```sh
   git switch --orphan brain-data-try
   git commit --allow-empty -m "test: 人が記録のブランチを作れないことを試す"
   git push origin HEAD:refs/heads/brain-data
   git switch develop && git branch -D brain-data-try
   ```

   push が通ったら、ruleset が効いていない。試しはここで止める。できた `brain-data` は、履歴の ruleset (削除の禁止) があるので消せない。`brain-data-history.json` の ruleset を一時的に止めて (`enforcement` を `disabled` にする) ブランチを消し、ruleset を元に戻す。原因を直してから、1 からやり直す

3. GitHub Actions がブランチを作り、更新できることを確かめる。次のワークフローを、試しのブランチ (`test/brain-data-ruleset`) にだけ置いて push する (develop には入れない)。ワークフローのファイルを HTTPS で push するには、トークンに `workflow` の権限が要る (gh の既定のトークンにはないので、`gh auth refresh -s workflow` で足す。SSH で push するなら要らない)。1回目の push でブランチを作り、その実行が終わってから、中身のないコミットをもう一度 push して更新する。続けて push すると、2つの実行が同時に動いてどちらもブランチがないと見るため、後の実行の push は、先にできたブランチを早送りで更新できないので拒まれ、ruleset が正しくても失敗に見える。2回目の実行では、1つ前のコミットへの force push と、ブランチの削除も試し、どちらも拒まれることを確かめる (通ったら実行を失敗にする)。どちらの実行も成功すれば、GitHub Actions を飛ばせるものとして受け付けていて、記録のワークフローも履歴を書き換えられない

   ```yaml
   # .github/workflows/try-brain-data-ruleset.yml (試しのブランチにだけ置く)
   name: 記録のブランチの ruleset を試す
   on:
     push:
       branches: [test/brain-data-ruleset]
   permissions:
     contents: write
   jobs:
     try:
       runs-on: ubuntu-latest
       timeout-minutes: 5
       steps:
         - name: 記録のブランチに、中身のないコミットを足す
           env:
             GH_TOKEN: ${{ github.token }}
           run: |
             remote="https://x-access-token:${GH_TOKEN}@github.com/${GITHUB_REPOSITORY}.git"
             git init -q try && cd try
             git config user.name "github-actions[bot]"
             git config user.email "41898282+github-actions[bot]@users.noreply.github.com"
             if git ls-remote --exit-code "$remote" refs/heads/brain-data >/dev/null; then
               git fetch -q "$remote" brain-data && git checkout -q FETCH_HEAD
             fi
             git commit -q --allow-empty -m "test: GitHub Actions が記録のブランチに書けるかを試す"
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

5. 試しのブランチ `test/brain-data-ruleset` を消す。記録のブランチに残った試しのコミット (中身のないもの) は、履歴を書き換えられないので残る
6. 結果 (GitHub Actions を受け付けたか、人が拒まれたか) を、そのプロジェクトの脳の置き場所の ADR の「結果」に書く
