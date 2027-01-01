# 脳の置き場所のインタビューの記録

[ADR 2026-12-31-brain-location](../../adr/2026-12-31-brain-location.md) を決めるためのインタビュー (2026-12-31。[Issue #122](https://github.com/ohr486/BrainCase/issues/122)) の質問と回答の要旨。

材料は、[mvv.md](../mvv.md) の「ケースと脳」、[glossary.md](../../../docs/spec/glossary.md) の「ケース」と「脳」、[roadmap.md](../../plan/roadmap.md) の M2 (データを取る仕組みと、BrainCase 自身の利用状況の取り込み)、[constraints.md](../../../docs/policy/constraints.md) の A-6、A-7、A-9、S-3、constraints 1-3 (BrainCase 自身にだけ当てはまる線は、BrainCase の脳の側に書く)、[constraints-interview.md](constraints-interview.md) の「Step 0 (ADR)」(脳の置き場所 (ディレクトリの構成))、tech-stack 1-1 (脳の置き場所とインフラの書き方は別の ADR にする)、[実行の上限の ADR](../../adr/2026-12-29-run-limits.md) (値は脳の置き場所が決まるまでワークフローに置く)、[CLAUDE.md](../../../CLAUDE.md) の「BrainCase 自身に足す線」(公開リポジトリに組織の内部の情報を書かない、月のコストの上限は席の料金のほかは 0) である。

このファイルは、会話の中だけで決まったことが埋もれないように残す記録である。

## ADR を書く前に調べたこと

| 事実 | 確度 | 出典 |
|---|---|---|
| GitHub Actions のログと成果物 (artifact) は、既定で 90 日で消える。public のリポジトリでは、1 日から 90 日の間でしか変えられない (private は 400 日まで) | 確認済み | GitHub の文書 (organization の Actions の成果物とログの保存期間) |
| ruleset の `creation`、`update`、`deletion` のルールは、飛ばせる人 (bypass) だけに、当たるブランチの作成、更新、削除を許す | 確認済み | GitHub の REST API の文書 (repository rules) |
| ruleset の飛ばせる人には GitHub App を入れられる (`actor_type` が `Integration`)。ただし、`GITHUB_TOKEN` が使う GitHub Actions の App を入れられるかは、文書に書かれていない | 確認済み (入れられるかは不明) | GitHub の文書 (ruleset の作り方、REST API の repository rules) |
| 工場のエージェントが動くジョブの `GITHUB_TOKEN` は、中身 (contents) を読むだけである。中身を書けるのは、工場の GitHub App のトークンである | 確認済み | `.github/workflows/factory.yml`、`factory-fix.yml`、`factory-review.yml` の `permissions` |

## 範囲

| # | 質問 (要旨) | 回答 (要旨) |
|---|---|---|
| 1-1 | この ADR の範囲。知識の構成、Step 4 のデータの置き場所、インフラの書き方の3つを1つの ADR にするか | 1つの ADR で3つとも決める。インフラは今ないので、方針だけを決める (4-1) |

## 知識の置き場所

| # | 質問 (要旨) | 回答 (要旨) |
|---|---|---|
| 2-1 | 各チームの脳 (知識の部分) は、どこに置くのを基本にするか | プロダクトと同じリポジトリに置く。エージェントがコードと一緒に読め、PR で人がレビューできる。今の BrainCase と同じ形 |
| 2-2 | BrainCase のリポジトリに混ざっている、ケースと BrainCase 自身の脳をどう分けるか | 同じリポジトリの中で、ディレクトリを分ける。ほかのチームと同じ形で BrainCase の脳を扱う |
| 2-3 | 脳のディレクトリの構成 | リポジトリの直下に `brain/` を置く。下に `adr/`、`plan/`、`spec/` (要件)、`policy/` (チームが変えた値や足した線と、そのチームのプロダクト自身の policy)、`data/` などを置く。BrainCase では、`docs/` と `templates/` をケースにし、BrainCase 自身の脳を `brain/` に移す |
| 2-4 | 今の `docs/policy/` の文書を、ケースと BrainCase 自身の脳にどう分けるか | 全チームの線と既定の値 (constraints、autonomy、quality) はケース。BrainCase というプロダクト自身のもの (mvv、persona、positioning、non-goals) と、それを決めた経緯 (`draft/`) は BrainCase の脳。ほかのチームは、自分の mvv などを自分の `brain/` に持つ |

## データの置き場所

| # | 質問 (要旨) | 回答 (要旨) |
|---|---|---|
| 3-1 | Step 4 の実行の記録 (成功/失敗、人の介入、コスト、リードタイム) と利用状況のデータを、どこに置くのを第一の候補にするか | 公開リポジトリのファイル。費用は 0。public の Actions のログはもともと誰でも見られるので、新しく出る情報は少ない |
| 3-2 | 公開リポジトリのどこに書くか (develop は PR と人の承認が必須で、ワークフローが実行のたびに直接は書けない) | 記録だけのブランチ (例: `brain-data`) に、記録のワークフローだけが追記する。ruleset で、工場のエージェント (GitHub App) が書き換えられないようにする。工場が自分の指標を書き換えると、昇格の判断が狂うため |
| 3-3 | 実行の記録に、人の GitHub のアカウント名を残すか | 役目 (人、工場、手元のエージェント) だけを残し、アカウント名は残さない。指標 (人の介入の回数など) は役目で数えられる |
| 3-4 | BrainCase 自身の利用状況は、何を公開の記録に取り込むか | GitHub の出来事 (Issue、PR、ラベル、レビュー、工場の実行など、公開リポジトリにもうある出来事) だけを、役目と数で取り込む。手元のエージェントの会話は取り込まない (組織の内部の情報が入りうるため) |

## インフラの書き方

| # | 質問 (要旨) | 回答 (要旨) |
|---|---|---|
| 4-1 | インフラの書き方を、今どこまで決めるか | 方針だけを決める。画面で手で作らず、コードか設定のファイルにしてリポジトリに置き、PR で人がレビューする。AWS などの道具 (Terraform、CDK など) は、最初にインフラを作るときに別の ADR で決める |
