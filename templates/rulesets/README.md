# ブランチの ruleset

develop と main を守る GitHub の ruleset を、JSON のファイルとして置く (どのプロジェクトにも共通)。人が gh (REST API) か GitHub の画面で入れる。設定を手で1つずつ選ぶと、プロジェクトごとにずれるため、ファイルを正本にする。

GitHub はこのファイルを自動では読まない。ファイルを変えたら、人が GitHub の ruleset も同じに直す (gh の PUT で上書きするか、画面で直す。下の「入れ方」)。このディレクトリの変更は、人が承認する (constraints.md の S-3)。

## ファイル

守りの ruleset を2つに分ける (ほかに、マージの方式を決める ruleset をブランチごとに1つずつ足す。下の「マージの方式を分ける理由と、ruleset の組み方」)。ruleset のルールは合わさって効き、飛ばせる人は ruleset ごとに決まるため、承認を飛ばしても、必須のチェックは飛ばせない (BrainCase で、必須のチェックが落ちた PR を管理者がマージできないことを確かめた。#29)。

| ファイル | 守ること | 飛ばせる人 |
|---|---|---|
| [required-checks.json](required-checks.json) | PR を必須にする。必須のチェック (出どころは GitHub Actions に限る)。force push と削除の禁止 | いない |
| [human-approval.json](human-approval.json) | 人の承認を1つ必須にする。新しい push で前の承認は外れる | 管理者だけ。PR のときだけ飛ばせる (人が1人の間に、人が出した PR をマージするため) |
| [merge-method-develop.json](merge-method-develop.json) | develop へのマージは Squash だけにする | いない |
| [merge-method-main.json](merge-method-main.json) | main へのマージは Merge commit だけにする | いない |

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

# ブランチに効いているルールを確かめる (マージの方式は、pull_request のルールの allowed_merge_methods)
gh api repos/OWNER/REPO/rules/branches/develop
gh api repos/OWNER/REPO/rules/branches/main

# 作られた ruleset を確かめる (名前、対象のブランチ、ルール、飛ばせる人)
gh api repos/OWNER/REPO/rulesets --jq '.[] | "\(.id) \(.name) \(.enforcement)"'
gh api repos/OWNER/REPO/rulesets/<id>

# 自分 (管理者) が飛ばせるかを確かめる。required-checks は never、human-approval は pull_requests_only (bypass_actors を空にしたなら never) になる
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
