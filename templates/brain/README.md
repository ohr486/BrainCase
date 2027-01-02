# 脳の構造 (brain/)

脳は、そのプロジェクトに固有の知識とデータである (要件、設計判断、そのプロダクト自身の policy と、プロジェクトが変えた値や足した制約、失敗の記録、KPI の定義、利用状況や市場のデータ、ユーザーの声)。この文書は、脳をどこに、どんな構成で置くか (脳の構造) を書く。脳の構造は、BrainCase を使うどのプロジェクトにも共通の仕組み (ケース) である。脳の中身は、各プロジェクトのものである。

- 決めた理由は、BrainCase 自身の [脳の置き場所の ADR](../../brain/adr/2026-12-31-brain-location.md) にある
- 言葉の意味 (ケース、脳) は [用語集](../../docs/spec/glossary.md) にある
- この構造を変えることは、どのプロジェクトにも影響するので、人が承認する (constraints.md の S-3)

## 置き場所

脳は、プロダクトと同じリポジトリの、直下の `brain/` に置く。エージェントがコードと一緒に読め、脳の変更をコードと同じ PR で人がレビューできるようにするため。

| 場所 | 置くもの |
|---|---|
| `brain/policy/` | そのプロダクト自身の policy (mvv、persona、positioning、non-goals) |
| `brain/policy/constraints-and-settings.md` | ケースの policy (constraints、autonomy、quality) の制約に加えて、そのプロジェクトに足す制約と、変えた既定の値と、決めた設定の値 (自律度の段階、品質の値、コストの上限、工場の App の名前など) |
| `brain/policy/draft/` | policy を決めた経緯 (インタビュー、解消した矛盾) |
| `brain/adr/` | ADR と、その一覧 (`README.md`)、ADR を決める前の調査のメモ (`research/`)。書き方は [templates/adr/](../adr/README.md) |
| `brain/plan/` | ロードマップなど、頻繁に更新する計画 |
| `brain/spec/` | 要件とユーザーストーリー |
| `brain/data/` | データ (実行の記録、利用状況など)。下の「データ」のとおり、記録だけのブランチに置く |

ケース (ケースの policy、共通の用語集と仕様、テンプレート) は、BrainCase のものを使い、プロジェクトの `brain/` に写さない。写すと、ケースの更新が届きにくくなるため。

## CLAUDE.md とのつなぎ方

- `CLAUDE.md` は、Claude Code が読む場所 (リポジトリの直下) に置き、作業の決まりと、ケースと `brain/` への道しるべを書く
- `brain/policy/constraints-and-settings.md` は、`CLAUDE.md` の中の `@brain/policy/constraints-and-settings.md` の行で取り込む。取り込んだファイルは、`CLAUDE.md` と一緒に起動のたびに読まれる (Claude Code の文書の「Import additional files」)。行をバッククォートで囲むと取り込まれないので、囲まない
- 取り込むファイルは、工場が PR の上で動くときに、PR のブランチのものが読まれる。claude-code-action は、PR のブランチの `CLAUDE.md` や `.claude/` を develop のものに戻すが、取り込まれるファイルは戻さない。そのため、取り込むファイルは `brain/policy/` (policy は人だけが変える) に置き、工場の修正のジョブは、`brain/policy/` を変えた PR を直さない (BrainCase の `.github/workflows/factory-fix.yml`)。工場が直す場所のファイルを、`CLAUDE.md` から取り込まない
- そのほかの脳の文書 (mvv、ADR など) は、`CLAUDE.md` から道しるべ (リンク) を張り、要るときに読ませる

## 守ること

- policy の文書 (`brain/policy/`) を変えるのは人である。エージェントは変更を提案してよいが、反映には人の承認が要る
- 工場が効かせる値 (1回の実行の上限など) の実体は、`brain/` に置かず、工場のエージェントが編集できない場所 (ワークフローなど) に置く。`brain/` は工場のエージェントが編集できるので、置くとエージェントが自分で値を緩められるため。`brain/policy/constraints-and-settings.md` には、置き場所と理由を書く
- 公開のリポジトリでは、脳に組織の内部の情報を書かない

## データ

- 実行の記録と利用状況は、`brain-data` のような記録だけのブランチの `brain/data/` に置く。記録はコードではないので、PR と人の承認が要る develop には置かない
- 書くのは記録のワークフローだけにし (記録だけを書く GitHub App のトークンで書く。[templates/github-app/](../github-app/README.md) の「記録の App」)、ruleset ([templates/rulesets/](../rulesets/README.md) の「記録だけのブランチを守る ruleset」) で、工場のエージェントが書き換えられないようにする。工場が自分の指標を書き換えると、自律度の昇格の判断が狂うため
- 人を表すものは、アカウント名ではなく役目 (人のアカウント、工場、ワークフロー、ほかのボット) だけを残す (constraints.md の A-6)。利用状況では、人と手元のエージェントを、作業の Issue の作業者で作業ごとに分ける
- 利用状況 (GitHub の出来事の取り込み) の形は、下の「利用状況」に書く

### 工場の実行の記録

工場の実行ごとの記録と、工場の PR ごとの記録を残す。[autonomy.md](../../docs/policy/autonomy.md) の昇格の条件と、[quality.md](../../docs/policy/quality.md) の「品質を測る」のうち修正なしでマージされた割合を、この記録から数える。

- 記録するのは、工場の作業だけにする。手元のエージェントの作業は、人が会話でその都度指示するので、人の介入の数え方が合わない。手元のエージェントと人の作業の数は、利用状況で数える
- 形式は JSON Lines (1行に1件の JSON) にする。書き足すだけにし、書いた行は書き換えない
- 種類ごとのディレクトリに、月ごとのファイルを置く (`brain/data/factory/agent_runs/2027-01.jsonl`、`brain/data/factory/pull_requests/2027-01.jsonl`)。1つのファイルが大きくならないようにするため。月は、記録の時刻 (エージェントの実行の記録は `finished_at`、PR の記録は `closed_at`) の UTC の月にする
- 時刻は ISO 8601 の UTC (`2027-01-01T00:00:00Z`) で書く。GitHub の API と同じ形にし、直すときの誤りを避けるため。人に見せるときに、そのプロジェクトの時刻に直す
- どの行にも、記録の形の版 (`schema`) を書く。記録の形の版は、その行がどの項目の決まり (スキーマ) で書かれたかを示す番号で、`1` から始める。項目を足す、消す、意味を変えるときは版を上げ、前の版の行はそのまま残す。数えるときは、版ごとに項目を読み分ける
- 人を表す項目は持たない (回数だけを数える)

エージェントの実行の記録 (`agent_runs`): 工場のエージェントの実行が1回終わるたびに1行書く。実装、修正、レビューのどれも書く。

| 項目 | 中身 |
|---|---|
| `schema` | 記録の形の版 (今は `1`) |
| `issue_number` | Issue の番号 (GitHub の API の `number`。`id` ではない) |
| `pr_number` | PR の番号 (GitHub の API の `number`。`id` ではない)。実装で PR ができなかったときは `null` |
| `run_id` | ワークフローの実行の ID (GitHub Actions の `github.run_id`) |
| `run_attempt` | そのワークフローの実行の試行の番号 (`github.run_attempt`。動かし直すと増える) |
| `job_type` | エージェントの実行の種類。`implement` (実装)、`fix` (修正)、`review` (レビュー)。1つのワークフローの実行に、実装とレビューのように複数の種類があるので、`run_id`、`run_attempt`、`job_type` の組で1回の実行を見分ける。同じ組を2回書かない |
| `result` | 実行がどう終わったか。`success` (終わった。実装では、PR ができた)、`no_pr` (実装が終わったが PR ができなかった)、`max_turns`、`max_budget`、`timeout` (1回の実行の上限に当たった)、`error` (失敗した)、`cancelled` (取り消された) |
| `turns` | ターン数。分からないときは `null` |
| `cost_usd` | AI のツールが出す見積もりの額 (請求の額ではない)。分からないときは `null` |
| `model` | 使ったモデル。分からないときは `null` |
| `started_at` | エージェントの実行が始まった時刻 |
| `finished_at` | エージェントの実行が終わった時刻 |

`turns`、`cost_usd`、`model` と、`result` の `max_turns` と `max_budget` は、エージェントのジョブの中にしかない値 (エージェントの申告) で、ワークフローがエージェントの実行の結果から取り出す。エージェントがわざと書き換えればごまかせる。ほかの項目と、ほかの `result` は、GitHub が付ける値 (ジョブと step の結果と時刻、PR) と、ワークフローがエージェントを動かす前に書く値 (`issue_number`、`pr_number`) から作るので、工場は書き換えられない。申告の値を書き換えても、どの `result` も `max_turns` か `max_budget` に変えられるだけで、`success` にはできないので、人の介入は減らない。申告の形が違えば申告はなかったことにし (値は `null`)、`model` はモデルの名前の形のときだけ書く (記録は消せないので、エージェントが好きな文を書けないようにする)。

PR の記録 (`pull_requests`): 工場の PR が閉じたとき (マージしたときと、マージせずに閉じたとき) に1行書く。閉じた PR を開き直して、また閉じたときは、閉じるたびに1行書く (`pr_number` と `closed_at` の組で見分ける)。数えるときは、`pr_number` ごとに `closed_at` が最も新しい行を使う。どの項目も GitHub が付ける値から作るので、工場は書き換えられない。

| 項目 | 中身 |
|---|---|
| `schema` | 記録の形の版 (今は `1`) |
| `issue_number` | Issue の番号 (GitHub の API の `number`。`id` ではない) |
| `pr_number` | PR の番号 (GitHub の API の `number`。`id` ではない) |
| `merged` | マージしたか (`true` か `false`) |
| `fix_requests` | 人が工場に修正を頼んだ回数 (BrainCase では `@braincase-factory` で始まるコメント) |
| `human_pushes` | 工場の App のほかが、PR のブランチに足したコミットの数 |
| `ready_at` | Issue に、工場が実装を始めてよい印 (BrainCase では `factory:ready`) を最後に付けた時刻 |
| `opened_at` | PR を作った時刻 |
| `checks_passed_at` | 閉じたときの PR の先頭のコミットで、必須のチェックがすべて通った時刻。通っていなければ `null` |
| `closed_at` | PR を閉じた時刻 (マージした時刻を含む) |

数え方:

| 数えるもの | 記録からの数え方 |
|---|---|
| 人の介入 (autonomy.md) | 工場の実装の実行 (`job_type` が `implement`) を1つの作業として、そのうち人が手を入れたものの割合。手を入れたとは、PR を作らずに止まった (`result` が `success` のほか) か、作った PR の記録 (`pr_number` でつなぐ) で `fix_requests` か `human_pushes` が 0 でない、または `merged` が `false` のこと。PR がまだ閉じていない作業は、結果が決まっていないので数えない。期間には、PR を作らずに止まった作業は `finished_at`、PR を作った作業は PR の `closed_at` で入れる |
| 自動でデプロイ・更新された回数 (autonomy.md) | PR の記録のうち、`merged` が `true` で、人の介入がないもの |
| 期間中の本番へのリリース、事故 (autonomy.md) | 本番がまだないプロジェクトでは数えるものがなく、0 とする。本番ができたら、記録の種類を足す |
| 修正なしでマージされた割合 (quality.md) | PR の記録のうち、`merged` が `true` のものの中で、人の介入がないものの割合 |
| リードタイム | マージした PR の記録で数える。`opened_at` − `ready_at` (PR ができるまで)、`checks_passed_at` − `opened_at` (最後の直しで必須のチェックが通るまで。修正を頼んだ PR では、人のレビューと修正の時間を含む)、`closed_at` − `checks_passed_at` (人がマージするまでの待ち) |
| コスト | エージェントの実行の記録の `cost_usd` の合計 |

BrainCase では、`mix brain_case.factory.count_records` (手元では `make count-records`) が、この表のとおりに期間を決めて数える。PR がまだ閉じていない作業は「結果待ち」として数を別に出し、壊れた行と、記録の形の版が知らない値の行は、数えずにファイルと行の番号を出す。リードタイムは、区間ごとに数と中央値と最大を出す。

### 利用状況

人とエージェントが、そのプロジェクトで GitHub をどう使ったか (起票、実装、レビュー、工場の作業への人の手入れなど) を、GitHub の出来事から取り込む。工場の実行の記録 (工場の作業だけ) では数えられない、人と手元のエージェントの作業を数えるため。

- 取り込むのは、GitHub の出来事のうち、Issue (作った、閉じた、開き直した)、PR (作った、マージした、閉じた、開き直した)、レビューとコメント、ラベルの付け外しだけにする。工場の実行は、工場の実行の記録を使う
- 自由記述 (タイトル、本文、コメントの本文) とアカウント名は取り込まない。番号、種類、ラベル、時刻、役目だけにする。取り込む時点で個人情報が入らないので、マスクの部品が要らない (constraints.md の A-6)
- 1日に1回、前の数日分 (UTC の日) の出来事をまとめて取り込む (BrainCase では3日分。取り込みが落ちた日を、次の実行で埋めるため)。それより長く落ちたときと、過去の分は、期間を決めて手で取り込む。どちらも、同じ出来事 (`event_id`) がもう書いてあれば書かない (重ねて取り込んでも、動かし直しても重ならない)
- 取り込みが続けて落ちたら、人に知らせる。重ねて取り込む日数と同じ回数だけ続けて落ちると、取り込めない日ができるためである。落ちていた期間は、原因を直してから、最後に取り込めた日から今日までを、期間を決めて手で取り込む。BrainCase では、定期の実行が2回続けて落ちたら、ワークフローが Issue を作る (開いている同じ題の Issue があれば、コメントを足す)。1回だけの失敗は、次の実行で埋まるので知らせない。手で取り込むときは、Actions の `activity record` を develop で手で動かし、`from` に最後に成功した定期の実行の日 (UTC) を入れ、`to` は空にする
- 出来事ごとに1行書く。形式、書き足すだけにすること、時刻、記録の形の版 (`schema`) は、工場の実行の記録と同じにする
- 月ごとのファイルに置く (`brain/data/activity/events/2027-01.jsonl`)。月は、出来事が起きた時刻 (`occurred_at`) の UTC の月にする
- 後から消された出来事 (消したコメントなど) は、取り込む前に消えていれば入らない

| 項目 | 中身 |
|---|---|
| `schema` | 記録の形の版 (今は `1`) |
| `event_id` | 出来事を見分ける値。作った出来事 (`issue_opened`、`pr_opened`) は `<event>:<番号>`、ほかは `<event>:<GitHub の API の id>` (例: `comment_created:123456`)。同じ値を2回書かない |
| `event` | 出来事の種類。`issue_opened`、`issue_closed`、`issue_reopened`、`pr_opened`、`pr_merged`、`pr_closed` (マージせずに閉じた。マージした PR に GitHub が付ける `closed` の出来事は、`pr_merged` と組になるので書かない)、`pr_reopened`、`review_submitted` (PR のレビュー)、`review_comment_created` (PR の行へのコメント)、`factory_review_created` (工場の AI のレビュー。工場の App の会話へのコメントのうち、本文が工場のレビューの印 (BrainCase では `<!-- braincase:factory-review -->`) で始まるもの (工場のワークフローがレビューを数えるときと同じ見分け方)。印があるかだけを読み、本文は書かない)、`comment_created` (Issue と PR の会話へのコメント。工場の AI のレビューを除く)、`label_added`、`label_removed` |
| `kind` | 出来事が起きた場所。`issue` か `pull_request` |
| `number` | Issue か PR の番号 (GitHub の API の `number`) |
| `actor_role` | 出来事を動かしたものの役目。`human` (人のアカウント。人と手元のエージェントは、同じ人のアカウントで操作するので分けない)、`factory` (工場の App)、`workflow` (GitHub Actions のワークフローのトークン)、`bot` (ほかの App とボット。Dependabot など)。GitHub の API が動かしたものを返さないときは `null` (消えたアカウントは、GitHub が多くの場合 `ghost` という人のアカウントで返すので `human` になる) |
| `work_issue` | 出来事が属する作業の Issue の番号。Issue の出来事はその Issue。PR の出来事は、PR がつながる Issue (工場の PR はブランチの名前、ほかの PR は本文の `Issue: #<番号>` の行から読み、その行がなければブランチの名前 (`<type>/<番号>-...`。`<type>` はコミットの種類 (BrainCase では CLAUDE.md の `feat`、`fix` など) だけ) から読む。本文は番号を読むだけで、書かない)。分からなければ `null` |
| `worker` | 作業の Issue の作業者 (`factory`、`local-agent`、`human`)。取り込むときに、作業の Issue の作業者のラベル (`worker:*`) から読む。ラベルがないか、2つ以上あるか、作業の Issue が分からなければ `null`。人と手元のエージェントは、この項目で作業ごとに分ける |
| `label` | ラベルの出来事 (`label_added`、`label_removed`) のときだけ、ラベルの名前。工場と Issue の仕組みのラベル (`type:*`、`needs:*`、`factory:*`、`worker:*`) のときだけ名前を書き、ほかは `other`。ほかの出来事では `null` |
| `review_state` | `review_submitted` のときだけ、レビューの種類 (`approved`、`changes_requested`、`commented`、`dismissed`)。取り込むときの状態で、後で取り下げた (`dismissed`) レビューは、元の種類が分からない。下書きのレビューは取り込まない。ほかの出来事では `null` |
| `occurred_at` | 出来事が起きた時刻 |

公開のリポジトリでは、外の人の fork の PR も、ブランチの名前と本文の行から作業の Issue を読むので、別の Issue の作業を名乗れる。外の人の操作は、もともと `human` として入るので、数の誤差として受け入れる (外からの PR が増えたら見直す)。

`worker` は、出来事が起きたときではなく、取り込むときのラベルである。1日に1回取り込むので、ほとんどの出来事では同じになる。作業者を後から直した Issue では、直す前の出来事も直した後の作業者で書く。

数え方 (期間は `occurred_at` で決める):

| 数えるもの | 記録からの数え方 |
|---|---|
| 起票 | `issue_opened` の数を、`actor_role` と `worker` ごとに |
| 実装 | `pr_opened` と `pr_merged` の数を、`worker` ごとに |
| レビュー | `review_submitted` と `factory_review_created` の数を、`actor_role` ごとに。行へのコメント (`review_comment_created`) は、レビューの中のものなので数に入れない。ただし、レビューを出さずに行へのコメントを1つ付けただけでも、GitHub は種類が `commented` のレビューを作るので、その分は `review_submitted` に入る。`review_submitted` は `review_state` ごとにも分けて、見分けられるようにする |
| 工場の作業への人の手入れ (補助) | `worker` が `factory` の作業で、`actor_role` が `human` の出来事の数 (工場の PR への修正の頼みやコメント、工場が実装を始めてよい印 (BrainCase では `factory:ready`) の付け直しなど)。人がすることに決まっている操作 (`issue_opened`、`type:*` と `worker:*` の `label_added`、工場が実装を始めてよい印の `label_added` のうち、Issue ごとに、記録の中で (数える期間の外も含めて) 最初の1回 (Issue に付けたものだけ。PR に付けた印は、最初でも数える)、`review_state` が `approved` の `review_submitted`、`pr_merged`) は数えない。2回目からの印の付け直しは、止まった作業や終わった作業のやり直しなので数える。承認は、取り込む前に外れると (新しい push で前の承認が外れる設定のとき) `dismissed` として入り、元の種類が分からないので、手入れに数える (数の誤差として受け入れる)。行へのコメント (`review_comment_created`) は、レビューの中のものなので数えない (`review_submitted` で数える)。昇格の条件の「人の介入」(autonomy.md) は、工場の実行の記録で数える。これは、その中身を見るための補助である |
| コスト | 利用状況にはない。工場の分は、工場の実行の記録の `cost_usd` で数える。手元のエージェントのコストは取り込まない |

BrainCase では、`mix brain_case.factory.count_activity` (手元では `make count-activity`) が、この表のとおりに期間を決めて数える。分けて数えた結果は、分け方の値ごとの数の一覧にし、役目や作業者が分からない (`null`) ものも1つの分け方として出す。壊れた行と、記録の形の表にない値の行は、数えずにファイルと行の番号を出す。
