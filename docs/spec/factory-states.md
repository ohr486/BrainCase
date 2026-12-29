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

    人->>Issue: 中身を確かめて factory:ready を付ける
    Issue->>実装: 起動する (factory.yml)
    実装->>Issue: factory:ready を外す
    実装->>PR: 作る (本文の Closes で Issue とつなぐ)
    実装->>Issue: factory:review を付ける
    実装->>レビュー: PR の番号を渡す
    レビュー->>PR: 意見をコメントする (承認しない)
    人->>PR: レビューし、承認してマージする
    PR->>Issue: Closes で閉じる。factory:review を外し、factory:done を付ける (factory-merged.yml)
    Issue->>Issue: チェックボックスが残っていれば開き直す (issue-checklist.yml)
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
    レビュー中 --> 終わった: PR がマージされた (factory:done、Issue が閉じる)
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
| 終わった | `factory:done` | 閉じている (チェックボックスが残っていれば、開き直される) |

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
| 実装のジョブが PR を作った | 実装中 | レビュー中 (`factory:review` を付ける) | ワークフロー | `factory.yml` の `Mark the issue as in review` |
| 上限に当たった、失敗した、PR ができなかった | 実装中 | 止まった (`factory:stopped` とコメント) | ワークフロー | `factory.yml` の `Report a stopped run` |
| 工場の PR がマージされた | レビュー中、止まった (止まる前に PR ができていた) | 終わった (`factory:review` と `factory:stopped` を外し、`factory:done` を付ける。Issue は `Closes` で閉じる) | ワークフロー (閉じるのは GitHub) | `factory-merged.yml` |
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
    人のレビュー中 --> マージ済み: 人が承認してマージする
    人のレビュー中 --> 閉じた: 人がマージせずに閉じる
    マージ済み --> [*]
    閉じた --> [*]
```

| 状態 | 見分け方 |
|---|---|
| AI のレビュー待ち | 工場の PR が開いていて、レビューのジョブが終わっていない |
| 人のレビュー中 | 印 (`<!-- braincase:factory-review -->`) のある工場の App のコメントか、レビューが止まったことのコメントが付いている。実装が PR を作った後に止まった場合は、どちらもなく、Issue に `factory:stopped` と止まったことのコメントがある |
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
| 承認してマージする | 人のレビュー中 | マージ済み | 人だけ (エージェントはマージも承認もしない) | ruleset (`templates/rulesets/`) |
| マージせずに閉じる | 人のレビュー中 | 閉じた | 人 | — |

AI のレビューは助言だけで、必須のチェックではない ([quality.md](../policy/quality.md))。指摘があっても、PR の状態は止めない。マージするかは人が決める。

## 今は扱わない場合

- 1つの Issue に工場の PR が2つある (止まる前にできた PR を残したまま、やり直した): 先に閉じた PR が `factory:review` を外し、残りの PR がレビューの途中でも外れたままになる。まれなので、起きたら考える
- 人が工場のラベルを手で付け外しした: ワークフローは、付いていないラベルは外さず、付いているラベルだけを扱う。状態がずれたら、人が直す
- PR のコメントで、工場に直させる流れ (修正のジョブ): これから足す。足すときに、PR の「修正中」の状態と、それを見分ける方法 (ラベルを足すかを含む) をここに書く
