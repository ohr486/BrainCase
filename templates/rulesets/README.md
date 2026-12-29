# ブランチの ruleset

develop と main を守る GitHub の ruleset を、JSON のファイルとして置く (全チームに共通)。人が gh (REST API) か GitHub の画面で入れる。設定を手で1つずつ選ぶと、チームごとにずれるため、ファイルを正本にする。

GitHub はこのファイルを自動では読まない。ファイルを変えたら、人が GitHub の ruleset も同じに直す (gh の PUT で上書きするか、画面で直す。下の「入れ方」)。このディレクトリの変更は、人が承認する (constraints.md の S-3)。

## ファイル

ruleset を2つに分ける。ruleset のルールは合わさって効き、飛ばせる人は ruleset ごとに決まるため、承認を飛ばしても、必須のチェックは飛ばせない (BrainCase で、必須のチェックが落ちた PR を管理者がマージできないことを確かめた。#29)。

| ファイル | 守ること | 飛ばせる人 |
|---|---|---|
| [required-checks.json](required-checks.json) | PR を必須にする。必須のチェック (出どころは GitHub Actions に限る)。force push と削除の禁止 | いない |
| [human-approval.json](human-approval.json) | 人の承認を1つ必須にする。新しい push で前の承認は外れる | 管理者だけ。PR のときだけ飛ばせる (人が1人の間に、人が出した PR をマージするため) |

- 必須のチェックの一覧 (`required_status_checks`) は、BrainCase のもの。ほかのチームは、読み込む前に自分のチームのチェックの名前に差し替える。`integration_id` の 15368 は GitHub Actions を表し、どのリポジトリでも同じ
- `human-approval.json` の `bypass_actors` (管理者。`RepositoryRole` の 5) は、人が1人のチームのための例外である。人が1人のチームはそのまま使う。人が2人以上のチームは、読み込む前に `bypass_actors` を空にする (ほかの人が承認する)

## 入れ方

JSON は、GitHub の REST API で ruleset を作るときの本文と同じ形である。gh で入れるか、画面で読み込む。どちらも、リポジトリの管理者の権限が要る。

### gh で入れる

リポジトリの直下で、管理者のアカウントで動かす (`OWNER/REPO` は対象のリポジトリ)。

```sh
# ruleset を作る
gh api --method POST repos/OWNER/REPO/rulesets --input templates/rulesets/required-checks.json
gh api --method POST repos/OWNER/REPO/rulesets --input templates/rulesets/human-approval.json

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
4. 2つとも作ったら、古い形のブランチ保護 (Settings → Branches) があれば外す

### 古い形のブランチ保護を外す理由

残すと、ruleset と合わさって効き、どちらで止まっているかが分かりにくくなる。
