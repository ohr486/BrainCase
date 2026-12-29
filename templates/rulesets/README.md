# ブランチの ruleset

develop と main を守る GitHub の ruleset を、JSON のファイルとして置く (全チームに共通)。人が GitHub の画面で読み込んで作る。設定を手で1つずつ選ぶと、チームごとにずれるため、ファイルを正本にする。

GitHub はこのファイルを自動では読まない。ファイルを変えたら、人が GitHub の ruleset も同じに直す (画面で直すか、ruleset を消して読み込み直す)。このディレクトリの変更は、人が承認する (constraints.md の S-3)。

## ファイル

ruleset を2つに分ける。ruleset のルールは合わさって効き、飛ばせる人は ruleset ごとに決まるため、承認を飛ばしても、必須のチェックは飛ばせない。

| ファイル | 守ること | 飛ばせる人 |
|---|---|---|
| [required-checks.json](required-checks.json) | PR を必須にする。必須のチェック (出どころは GitHub Actions に限る)。force push と削除の禁止 | いない |
| [human-approval.json](human-approval.json) | 人の承認を1つ必須にする。新しい push で前の承認は外れる | 管理者だけ。PR のときだけ飛ばせる (人が1人の間に、人が出した PR をマージするため) |

- 必須のチェックの一覧 (`required_status_checks`) は、BrainCase のもの。ほかのチームは、読み込む前に自分のチームのチェックの名前に差し替える。`integration_id` の 15368 は GitHub Actions を表し、どのリポジトリでも同じ
- `human-approval.json` は、どのチームもそのまま使う
- 管理者 (`RepositoryRole` の 5) が飛ばせるのは、人が1人の間だけの例外である。人が2人以上になったら、`bypass_actors` を空にする

## 読み込み方

1. リポジトリの Settings → Rules → Rulesets を開く
2. New ruleset → Import a ruleset で、JSON のファイルを選ぶ
3. 確認の画面で、名前、対象のブランチ (develop と main)、ルール、Bypass list を確かめて、Create を押す。`human-approval.json` では、Bypass list が「Repository admin」の「For pull requests only」になっていることを確かめる
4. 2つとも作ったら、古い形のブランチ保護 (Settings → Branches) があれば外す。残すと、ruleset と合わさって効き、どちらで止まっているかが分かりにくくなる
