# 工場の Issue と PR の状態

工場 (課題を自動で実装する仕組み。#2 の Step 3) が扱う Issue と PR の状態と、状態が変わるきっかけをまとめる。ラベルの付け外しをするワークフローと文書は、遷移をここから参照し、写さない。遷移を変える PR は、この文書も一緒に直す。

- ラベルの意味の一覧と、だれが付け外ししてよいかの決まりは [templates/issue/README.md](../../templates/issue/README.md) にある (全チームに共通)。この文書は、BrainCase 自身の工場の遷移を書く
- ワークフローの変更は人がレビューする (constraints.md の A-2)。この文書の変更も、ワークフローの変更と同じく PR で人がレビューする
- 図は Mermaid で書く。図の中の文には `#` を書かない (Mermaid が文字の番号の印として読み、そこで文が切れる)

## 全体の流れ

```mermaid
sequenceDiagram
    actor 人
    participant Issue
    participant 実装 as 実装のジョブ
    participant PR
    participant レビュー as レビューのジョブ
    participant 修正 as 修正のジョブ

    人->>Issue: 中身を確かめて factory:ready を付ける
    Issue->>実装: 起動する (factory.yml)
    実装->>Issue: factory:ready を外す
    実装->>PR: 作る (Issue とはブランチの名前でつなぐ。本文に Issue を閉じる言葉を書かない)
    実装->>Issue: factory:review を付ける
    実装->>レビュー: PR の番号を渡す
    レビュー->>PR: 意見をコメントする (承認しない)
    opt 直してほしいところがあるとき
        人->>PR: @braincase-factory で始まるコメントで頼む
        PR->>修正: 起動する (factory-fix.yml)
        修正->>PR: 直して、同じブランチに push する
        修正->>レビュー: もう一度レビューする
        レビュー->>PR: 意見をコメントする
    end
    人->>PR: レビューし、承認してマージする
    PR->>Issue: factory:review を外し、factory:done を付ける (factory-merged.yml)
    PR->>Issue: PR の本文で満たしたとした項目のチェックボックスを埋め、数をコメントする (factory-merged.yml)
    alt 残りがない
        PR->>Issue: 完了で閉じる (factory-merged.yml)
    else 残りがある
        人->>Issue: 残りを確かめて埋め、完了で閉じる
        Issue->>Issue: まだ残っていれば開き直す (issue-checklist.yml)
    end
```

## Issue の状態

工場の Issue の状態は、工場のラベル (`factory:*`) と、Issue が開いているか閉じているかで決まる。工場のラベルは、同時に1つだけ付く。

```mermaid
stateDiagram-v2
    [*] --> 待ち: Issue を作る
    待ち --> 実装中: 人が factory:ready を付ける
    実装中 --> レビュー中: PR ができた (factory:review)
    実装中 --> 止まった: 上限、失敗、PR ができない (factory:stopped)
    止まった --> 実装中: 人が factory:ready を付け直す
    止まった --> 終わった: 止まる前にできた PR がマージされた (factory:done)
    レビュー中 --> 終わった: PR がマージされた (factory:done。チェックボックスがすべて埋まれば Issue が閉じる)
    レビュー中 --> 待ち: PR がマージされずに閉じた (factory:review を外す)
    終わった --> 実装中: 開き直した Issue に、人が factory:ready を付け直す
    終わった --> [*]
```

| 状態 | 工場のラベル | Issue |
|---|---|---|
| 待ち | なし | 開いている |
| 実装中 | なし (`factory:ready` は動き始めに外す。同じ Issue の前の実行が動いていると順番を待ち、動き始めるまでは `factory:ready` が付いたまま) | 開いている |
| レビュー中 | `factory:review` | 開いている |
| 止まった | `factory:stopped` | 開いている |
| 終わった | `factory:done` | マージでチェックボックスがすべて埋まれば、閉じている。残りがあれば、人が埋めて閉じるまで開いている (埋めずに閉じると、開き直される) |

工場のラベルとは別に、Issue の中身を確かめるラベルがある。工場の状態とは独立に付け外しされる。

| ラベル | 付くとき | 外れるとき |
|---|---|---|
| `needs:template` | 見出しか必須の欄が欠けている | 本文を直して、そろったとき |
| `needs:checklist` | 完了で閉じたのに、埋めていないチェックボックスが残っている (開き直す) | 埋めて、完了で閉じ直したとき |

### Issue の遷移

| きっかけ | 前 | 後 | だれが | 実装している場所 |
|---|---|---|---|---|
| Issue を作る、直す、開き直す、ラベルを変える | (どれでも) | 欠けがあれば `needs:template` を付け、そろえば外す | ワークフロー | `issue-check.yml` |
| `factory:ready` を付ける | 待ち、止まった、終わった | 実装中 | 人だけ (S-4) | — |
| 実装のジョブが動き始める | (`factory:ready` が付いた) | 実装中 (`factory:ready`、`factory:stopped`、`factory:review`、`factory:done` を外す) | ワークフロー | `factory.yml` の `Mark the issue as taken` |
| 実装のジョブが PR を作った | 実装中 | レビュー中 (`factory:review` を付ける。PR の本文に Issue を閉じる言葉があれば、外すよう Issue にコメントする) | ワークフロー | `factory.yml` の `Mark the issue as in review` |
| 上限に当たった、失敗した、PR ができなかった | 実装中 | 止まった (`factory:stopped` とコメント) | ワークフロー | `factory.yml` の `Report a stopped run` |
| 工場の PR がマージされた | レビュー中、止まった (止まる前に PR ができていた) | 終わった (`factory:review` と `factory:stopped` を外し、`factory:done` を付ける) | ワークフロー | `factory-merged.yml` の `Relabel the linked issue` |
| 工場の PR がマージされた (チェックボックス) | 終わった | PR の本文で満たしたとした項目に当たるチェックボックスを埋め、埋めた数と残りの数をコメントする。残りがなければ完了で閉じ、`needs:checklist` が付いていれば外す。残りがあれば開いたまま | ワークフロー (人のマージを、確かめた印とみなす) | `factory-merged.yml` の `Fill the checkboxes of the linked issue` |
| 工場の PR がマージされずに閉じた | レビュー中、止まった | レビュー中なら待ち (`factory:review` を外す)。止まったなら、止まった印を残す | ワークフロー | `factory-merged.yml` |
| 完了で閉じたのに、チェックボックスが残っている | (閉じた Issue) | 開き直し、`needs:checklist` とコメント (工場のラベルはそのまま) | ワークフロー | `issue-checklist.yml` |
| チェックボックスをすべて埋めて、完了で閉じた | (閉じた Issue) | `needs:checklist` を外し、コメントを書き換える | ワークフロー | `issue-checklist.yml` |
| 見送りや重複で閉じた (Close as not planned) | (どれでも) | チェックボックスは確かめない | 人 | — |

## PR の状態

工場の PR (作ったのが工場の App) の状態は、PR のラベルではなく、目に見える事実で決める。今は PR にラベルを付けない。

```mermaid
stateDiagram-v2
    [*] --> AIのレビュー待ち: 実装のジョブが PR を作る
    AIのレビュー待ち --> 人のレビュー中: AI のレビューのコメントが付いた
    AIのレビュー待ち --> 人のレビュー中: AI のレビューが止まった (止まったことのコメント)
    AIのレビュー待ち --> 人のレビュー中: 実装が PR を作った後に止まり、レビューのジョブが動かなかった
    人のレビュー中 --> 人のレビュー中: 人か手元のエージェントが直して push する
    人のレビュー中 --> 修正中: 人が @braincase-factory で始まるコメントで頼む
    修正中 --> AIのレビュー待ち: 直して push した
    修正中 --> 人のレビュー中: 修正が止まった (止まったことのコメント)
    人のレビュー中 --> マージ済み: 人が承認してマージする
    人のレビュー中 --> 閉じた: 人がマージせずに閉じる
    マージ済み --> [*]
    閉じた --> [*]
```

| 状態 | 見分け方 |
|---|---|
| AI のレビュー待ち | 工場の PR が開いていて、レビューのジョブが終わっていない |
| 人のレビュー中 | 印 (`<!-- braincase:factory-review -->`) のある工場の App のコメントか、レビューが止まったことのコメントが付いている。実装が PR を作った後に止まった場合は、どちらもなく、Issue に `factory:stopped` と止まったことのコメントがある |
| 修正中 | 工場の修正 (`factory-fix.yml`) が動いている。工場の App の進み具合のコメント (Action が書く) が、作業中の印になる。PR のラベルは付けない |
| マージ済み | PR がマージされた |
| 閉じた | PR がマージされずに閉じた |

### PR の遷移

| きっかけ | 前 | 後 | だれが | 実装している場所 |
|---|---|---|---|---|
| 実装のジョブが PR を作る | — | AI のレビュー待ち。必須のチェック (`ci.yml`、`elixir.yml`) が動く | ワークフロー (工場の App) | `factory.yml` の `implement` |
| レビューのジョブがコメントを書いた | AI のレビュー待ち | 人のレビュー中 | ワークフロー (工場の App) | `factory.yml` の `review` |
| レビューのジョブが止まったか、コメントを書けなかった | AI のレビュー待ち | 人のレビュー中 (止まったことのコメント。PR はそのまま人のレビューに回る) | ワークフロー | `factory.yml` の `Report a stopped review` |
| 実装が PR を作った後に、上限に当たったか失敗した | AI のレビュー待ち | 人のレビュー中 (レビューのジョブは動かず、AI のレビューはない。止まったことは Issue にだけ書かれる。実行の上限の ADR のとおり、PR はそのまま人のレビューに回る) | ワークフロー | `factory.yml` の `review` の条件 (実装のジョブの成功) |
| 直して push する | 人のレビュー中 | 人のレビュー中 (必須のチェックが動き直し、前の承認は外れる) | 人か、手元のエージェント | — |
| `@braincase-factory` で始まるコメントを書く | 人のレビュー中 | 修正中 | リポジトリに書き込める人だけ (App やボットのコメントでは動かない) | `factory-fix.yml` の `fix` の条件 |
| 修正のジョブが直して push した | 修正中 | AI のレビュー待ち (必須のチェックが動き直し、前の承認は外れる。レビューのジョブをもう一度呼ぶ) | ワークフロー (工場の App) | `factory-fix.yml` の `fix` と `review` |
| 修正のジョブが止まったか、工場で直せない PR だった (docs/policy/ を変えている、など) | 修正中 | 人のレビュー中 (止まったことのコメント) | ワークフロー | `factory-fix.yml` の `Report a stopped fix` |
| 承認してマージする | 人のレビュー中 | マージ済み | 人だけ (エージェントはマージも承認もしない) | ruleset (`templates/rulesets/`) |
| マージせずに閉じる | 人のレビュー中 | 閉じた | 人 | — |

AI のレビューは助言だけで、必須のチェックではない ([quality.md](../policy/quality.md))。指摘があっても、PR の状態は止めない。マージするかは人が決める。

## 今は扱わない場合

- 1つの Issue に工場の PR が2つある (止まる前にできた PR を残したまま、やり直した): 先に閉じた PR が `factory:review` を外し、残りの PR がレビューの途中でも外れたままになる。まれなので、起きたら考える
- 人が工場のラベルを手で付け外しした: ワークフローは、付いていないラベルは外さず、付いているラベルだけを扱う。状態がずれたら、人が直す
- 人が作った PR を、工場に直させる: 修正のジョブは、工場が作った PR でだけ動く。必要になったら広げる
- 行ごとのレビューコメントで頼む: 今は、PR の会話のコメントだけを見る。使ってみてから足す
- 工場の PR の本文に、Issue を閉じる言葉 (`Closes #番号` など) が残ったままマージした: GitHub が Issue を閉じ、`issue-checklist.yml` が埋める前の本文で開き直すことがある。`factory-merged.yml` は埋めて、残りがなければ閉じ直すが、開き直しが後になると開いたままになる。そのときは人が閉じる (PR を作ったときに、外すよう Issue にコメントする)
- `factory-merged.yml` が Issue の本文を読んでから書き換えるまでの間 (数秒) に、人が本文を直した: その直しは消える

## 人の操作

- 工場に実装させる: Issue の中身を確かめて、`factory:ready` を付ける
- 工場に直させる: 工場の PR に、`@braincase-factory` で始まるコメントで、直してほしいことを書く (例: 「@braincase-factory AI のレビューの 1 を直して。2 は直さなくてよい」)。どの指摘を直すかは人が決める。1回のコメントで1回直す
  - PR の本文も直させられる (例: 「@braincase-factory PR の本文の終わりの条件の根拠を、今の変更に合わせて直して」)。エージェントは新しい本文をファイルに書き、ワークフローが確かめてから本文を書き換える (`factory-fix.yml` の `Update the pull request body`)。Issue を閉じる言葉 (`Closes #番号` など) がある本文では書き換えず、PR にコメントで知らせる。PR の状態は変わらない
- マージする: 必須のチェックが通り、AI のレビューと修正の結果を確かめてから、承認してマージする。PR の本文の `[x]` の項目は、マージの後にワークフローが Issue のチェックボックスを埋めるのに使う (#54)。根拠を確かめられない項目は、マージの前に PR の本文で `[ ]` に戻す。Issue のチェックボックスは手で埋めない
- マージの後に残りがあれば: Issue の残りのチェックボックスを確かめて埋め、完了で閉じる
