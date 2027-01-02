# CLAUDE.md

## プロジェクト概要

BrainCase は、**Software Factory** および **Dark Software Factory** を実現するためのシステム/ツール群である。

- **Software Factory**: 要件定義・設計・実装・テスト・レビュー・リリース・運用 (効果の測定と、学びを次の課題に戻すことを含む) といったソフトウェア開発の工程を、AI エージェントとツールのパイプラインとして体系化・自動化し、再現性のある形でソフトウェアを生産する仕組み。
- **Dark Software Factory**: 消灯した無人工場 (lights-out factory) のように、人間が工程に介在せず、エージェントが自律的に開発サイクルを回し続ける状態。人間は目標・制約・品質基準の設定と、結果の監督に役割を限定する。

本リポジトリのコード・ツールは、この 2 つを段階的に実現することを目的とする。

## 開発ガイド: 判断の基準 (policy)

`docs/policy/` (どのプロジェクトにも共通の制約と既定の値。ケース) と `brain/policy/` (BrainCase というプロダクト自身の policy。脳) の文書は、このプロジェクトの開発ガイドである。作業を始める前に、まずこれらを読む。

- [brain/policy/mvv.md](brain/policy/mvv.md): ミッション・ビジョン・バリュー
- [brain/policy/persona.md](brain/policy/persona.md): 誰のために作るか (主要・副次・反ペルソナと、要件がぶつかったときの優先順位)
- [brain/policy/positioning.md](brain/policy/positioning.md): 競合と何をそろえ、何を独自にするか (機能を判定する枠組みと、その判定)
- [brain/policy/non-goals.md](brain/policy/non-goals.md): 将来も扱わない領域と、自分では作らず部品に任せる領域 (自前で作ることを考える条件)
- [docs/policy/constraints.md](docs/policy/constraints.md): BrainCase を使うどのプロジェクトにも課す制約 (常に守る制約と今の段階の制約、高リスクの定義)
- [docs/policy/autonomy.md](docs/policy/autonomy.md): 自律度の段階 (L0〜L4)、昇格と降格の条件、今の段階の制約を外す段階
- [docs/policy/quality.md](docs/policy/quality.md): 品質基準 (何を品質とするか、品質ゲートで止めるもの、人のレビューで見ること、品質の測り方)

### policy を読み直すとき

次のときは、作業の途中でも policy の文書を読み直す。

- 機能を提案する前
- 修正の影響範囲を見積もるとき
- 判断に迷ったとき
- 言葉の意味に迷ったとき (用語集を見る。ない言葉や、意味の違う使い方を見つけたら、足すか直す PR を出す。言葉の意味を変える直しは、人に確かめてから出す)

### 機能を足すか削るかを判断するとき

1. [docs/policy/constraints.md](docs/policy/constraints.md) (制約) に反しないかを確かめる
2. [brain/policy/non-goals.md](brain/policy/non-goals.md) の non-goal に当たらないかと、広げたくなりやすい領域の範囲を越えないかを確かめる。どちらかに当たるなら作業せず、どれに当たるかを示して人に返す
3. [brain/policy/mvv.md](brain/policy/mvv.md) のバリューを、**1位から順に**照らし合わせる
4. 照らし合わせた結果 (どのバリューに照らして、どう判断したか) を提案に添えてから提案する

### 判断が割れたときの優先順位

1. **[constraints.md](docs/policy/constraints.md)** (制約): バリューの順位と関係なく守る
2. **[クオリティ](docs/policy/quality.md)**: すべてのバリューの前提
3. **non-goals.md** (扱わない領域): バリューより優先する。越えるときは人に回す
4. **バリュー**: mvv.md に書いた順で優先する

### policy の変更

`docs/policy/` と `brain/policy/` の文書を変更できるのは人だけ。エージェントは変更を提案してよいが、反映には人の承認が必要。

## 仕様 (spec)

- [docs/spec/glossary.md](docs/spec/glossary.md): 用語集 (言葉の意味と、間違えやすい言葉との違い)。言葉の意味に迷ったときに読む。エージェントは言葉を足したり直したりする PR を出してよい (マージするのは人)。言葉の意味を変える直しは、人に確かめてから出す
- [docs/spec/factory-states.md](docs/spec/factory-states.md): 工場が扱う Issue と PR の状態と、ラベルの遷移 (どのきっかけで、だれが、どのワークフローで変えるか)。工場のワークフローのラベルの扱いを変える PR は、この文書も一緒に直す
- 上の2つは、BrainCase を使うどのプロジェクトにも共通の言葉と仕組みなので、ケースとして `docs/spec/` に置く
- BrainCase 自身の要件とユーザーストーリーは、BrainCase の脳として `brain/spec/` にまとめていく (まだない。[脳の置き場所の ADR](brain/adr/2026-12-31-brain-location.md))

## 計画 (plan)

- [brain/plan/roadmap.md](brain/plan/roadmap.md): BrainCase 自身のマイルストーン、今はやらない領域と見直す条件、見直しの時期。機能を提案する前と、作業の優先順位を決めるときに読む。進み具合の更新 (終わった印と、終わった日) はエージェントが PR で出してよいが、マイルストーンの中身、順番、予定の時期を変えるのは人が決める

## 作業で守ること

- Issue や PR で決まった判断は、閉じる前に `docs/` か `brain/` の文書に移す。Issue や PR は埋もれるため、長く残す場所にしない。決まりは正本 (policy、spec、CLAUDE.md など) に短く書き、経緯 (いつ、どこで、誰が決めたか、前はどうだったか) は、後から追えればよいので、ADR か PR に書く。正本と記録の分け方は [quality.md](docs/policy/quality.md#文書の正本と記録)
- 設計の判断のうち、部品の選定、自前で作るかどうか、実行基盤と技術スタック、脳の置き場所、後から変えるのにコストがかかる構成は、[templates/adr/README.md](templates/adr/README.md) の書き方で ADR にし、`brain/adr/` に置く。どの ADR も PR で人が承認する (自前で作るかの判断の条件は [non-goals.md](brain/policy/non-goals.md))。ADR に当たらない小さな設計の判断は、理由をその判断が効く場所 (コードや、関係する文書) に残す。PR の説明だけに残さない
- Issue は、テンプレート ([templates/issue/README.md](templates/issue/README.md)) から作る。白紙の Issue は作らず、質問や相談は Discussions に書く。CLI や API で作るときも、フォームと同じ見出しで本文を書き、必須の欄を埋める (欠けていると、`.github/workflows/issue-check.yml` が `needs:template` ラベルとコメントで知らせる。直すと外れる)。`factory:ready` ラベルは、人が中身を確かめてから付ける。付けてよいのは、作業者 (誰がやるか。テンプレートの必須の欄で、`worker:*` のラベルになる) が工場 (`worker:factory`) の Issue だけ (基準は templates/issue/README.md の「作業者」。ほかの Issue では工場が止めて外す)。終わりの条件と完了の定義のチェックボックスがすべて埋まっていることを、完了の条件にする (当てはまらない項目は「→ 該当なし」と理由を書いて埋める。埋めずに完了で閉じると、`.github/workflows/issue-checklist.yml` が開き直し、`needs:checklist` ラベルとコメントで知らせる)
- 成果物の品質に影響する知識は、リポジトリに置く。個人の memory には、品質に影響しない好みだけを置く
- 本リポジトリは public である。Issue・PR・コメント・文書には、組織の内部の情報を一般化して書く

### BrainCase 自身に足す制約と設定

BrainCase 自身を作るときに守る制約と、変えた既定の値と、決めた設定の値 (コストの上限、1回の実行の上限、工場の道具の安全、工場の GitHub App と認証、自律度、品質ゲートなど) は、[brain/policy/constraints-and-settings.md](brain/policy/constraints-and-settings.md) にある (BrainCase 自身の脳)。次の行で取り込むので、Claude Code は起動のたびに読む。

@brain/policy/constraints-and-settings.md

## 現状

- 初期段階。技術スタックは Elixir ([技術スタックの ADR](brain/adr/2026-12-28-tech-stack.md))。Elixir のプロジェクトは `app/` に置く (`app/mix.exs`、`app/lib/`、`app/test/`)。リポジトリの直下には置かない
- Erlang/OTP と Elixir の版は `app/.tool-versions` で固定する (CI と、手元のコンテナのイメージがそろえる)。手元での作業は、下の「手元での作業」のとおり docker compose と make で行う

| ディレクトリ | 内容 |
|---|---|
| `app/` | BrainCase 本体の Elixir のプロジェクト (`lib/` にコード、`test/` にテスト) |
| `docs/policy/` | 長く変わらない判断の基準 (policy) のうち、どのプロジェクトにも共通の制約と既定の値 (constraints、autonomy、quality。ケース) |
| `brain/` | BrainCase 自身の脳 ([脳の置き場所の ADR](brain/adr/2026-12-31-brain-location.md)) |
| `brain/policy/` | BrainCase というプロダクト自身の policy (mvv、persona、positioning、non-goals) と、BrainCase 自身に足す制約と設定 (`constraints-and-settings.md`) |
| `brain/policy/draft/` | policy と計画を決めた経緯の記録 (インタビュー、解消した矛盾) |
| `docs/spec/` | 仕様のうち、どのプロジェクトにも共通のもの (用語集、工場の Issue と PR の状態。ケース) |
| `brain/spec/` | BrainCase 自身の要件とユーザーストーリー (まだない) |
| `brain/plan/` | 頻繁に更新する計画 (ロードマップ) |
| `brain/adr/` | BrainCase 自身の設計判断の記録 (ADR) と、その一覧。ADR を決める前の調査のメモは `brain/adr/research/` |
| `templates/prompts/` | 共通で使えるプロンプトのテンプレート |
| `templates/adr/` | ADR の書き方とテンプレート (どのプロジェクトにも共通) |
| `templates/issue/` | Issue テンプレートの正本 (どのプロジェクトにも共通)。BrainCase 自身の写しは `.github/ISSUE_TEMPLATE/` |
| `templates/rulesets/` | develop と main と、記録だけのブランチを守る GitHub の ruleset (JSON。どのプロジェクトにも共通)。人が gh (REST API) か GitHub の画面で入れる |
| `templates/github-app/` | 工場のエージェントが GitHub で名乗る App と、記録のワークフローが記録だけのブランチに書く App (記録の App) の作り方 (runbook) と設定の値 (どのプロジェクトにも共通)。App と秘密鍵は人が作る |
| `templates/repo-settings/` | リポジトリの設定 (マージの方式、マージ後のブランチの削除、GitHub Actions の権限) の JSON (どのプロジェクトにも共通)。人が gh (REST API) で入れる |
| `templates/labels/` | 工場と Issue の仕組みが使うラベル (`type:*`、`needs:*`、`factory:*`、`worker:*`) の名前、色、説明の JSON (どのプロジェクトにも共通)。人が gh で入れる |
| `templates/brain/` | 脳 (`brain/`) の構造 (どこに何を置くか) の説明 (どのプロジェクトにも共通) |
| `templates/claude-token/` | 工場のエージェントが Claude のサブスクリプションで動くためのトークンの作り方 (runbook。どのプロジェクトにも共通)。トークンは人が作り、人がシークレットに置く |

### 手元での作業 (docker compose と make)

手元での作業は、次の方針で行う。人もエージェントも同じにする。

- Elixir、iex、mix を手元で直接動かさない。docker compose (`compose.yaml`) のコンテナの中で動かす。コンテナのイメージは `app/Dockerfile` で、Erlang/OTP と Elixir の版は `app/.tool-versions` とそろえる (ずれていたら CI の `elixir / ...` のジョブが落ちる)
- 操作は、リポジトリの直下の `Makefile` から `make` で行う。`docker compose` を直接叩かない。足りない操作があれば、`Makefile` に足す
- 文書のチェック (Markdown の書式、リンク、秘密の情報。ワークフローとシェルスクリプトの検査も含める) も、CI と同じ版の道具をコンテナで動かす (`make docs-check`)
- 手元で必要なのは、Docker (compose を含む) と make だけである。ただし、マージ済みの手元のブランチを消す操作 (`make prune-branches`) だけは、PR がマージ済みかを確かめるのに gh も要る (git だけでは、Squash でマージしたブランチと、マージせずにリモートで消したブランチを見分けられない)
- 工場のエージェント (GitHub Actions のランナーで動く) は、この方針の例外である。ランナーでは docker compose を使わず、mix を直接動かす。文書のチェックの道具は入れておらず、必須のチェックに任せる。手元の確かめは変更の種類で分け、`app/` の下を変えたときだけ mix の品質ゲートを通す (やり方は [.github/factory/prompts/](.github/factory/prompts/README.md) の指示)

| 操作 | コマンド |
|---|---|
| 操作の一覧 | `make help` |
| 最初に一度だけ (コンテナを作り、依存を入れる) | `make setup` |
| iex を開く | `make iex` |
| テスト (`mix test` の引数は `ARGS`。例: `make test ARGS="--seed 123"`) | `make test` |
| BrainCase の版を出す (`mix brain_case.version`。使い方は `mix brain_case.version --help`) | `make version` |
| CI (`elixir.yml`) と同じ品質ゲート (format、`--warnings-as-errors`、`credo --strict`、Dialyzer、依存の脆弱性、テストとカバレッジ) | `make check` |
| 依存するライブラリの脆弱性 (Hex のセキュリティ勧告) と、取り下げられた依存 | `make audit` |
| 工場の実行の記録を数える (記録だけのブランチを取り出し、`mix brain_case.factory.count_records` で数える。期間は UTC) | `make count-records FROM=2027-01-01T00:00:00Z TO=2027-02-01T00:00:00Z` |
| 利用状況を数える (記録だけのブランチを取り出し、`mix brain_case.factory.count_activity` で数える。期間は UTC) | `make count-activity FROM=2027-01-01T00:00:00Z TO=2027-02-01T00:00:00Z` |
| マージ済みの手元の作業ブランチを消す (リモートで消えたブランチのうち、develop への PR がマージ済みで、その最後のコミットが手元のブランチの先頭と同じものだけ。gh が要る) | `make prune-branches` |
| コードの書式を直す | `make format` |
| 文書のチェック (`ci.yml` と同じもの。起動のたびに読む文書の字数の上限 (`make docs-size`) と、ワークフローとシェルスクリプトの検査 (`make workflows-lint`) を含む。外のリンクは `make links-external`) | `make docs-check` |
| コンテナと、依存とビルドの結果を消す | `make clean` |

人と、手元で動くエージェント (Claude Code など) は、PR を出す前に、`make check` と `make docs-check` を通す (工場のエージェントは上の例外のとおり)。

性質のテスト (プロパティベーステスト。StreamData の `property`) は、値を乱数で作るので、変更と関係なく、前からあった不具合で落ちることがある。再実行で通して済ませず、CI のログの乱数の種 (`Running ExUnit with seed: <種>`) と、縮めた入力 (失敗の表示にある) を添えて Issue にする。手元では `make test ARGS="--seed <種>"` で再現する

手元で動くエージェントは、PR を出したら、人に渡す前に、書いた文脈を持たないレビューに PR を読ませる。書いたときの考えに引きずられて見落とさないためである。

- レビューは、サブエージェント (書いた会話を引き継がないもの) か新しいセッションでする。書いたときの考えや、正しいはずだという結論は渡さない
  - 渡す情報: PR の番号と、観点の正本 ([quality.md](docs/policy/quality.md) の「人のレビュー」)。直した後のレビューでは、直したコミットの範囲も渡す (PR の本文を直したときは、直した節も)
  - やり方の指示: 読むだけで、直さない (ファイルの編集、ブランチや作業ツリーの操作、push、PR へのコメントをしない)。PR の後のファイルは、作業ツリーではなく `git show origin/<ブランチ>:<パス>` で読む (作業ツリーは、書いた側がブランチを変えたり、push していない変更があったりして、PR と違うことがある)。指摘は、quality.md のとおり重さで分け (直さないと誤りになるもの / 好みの範囲のもの)、場所と直す案を添えて返す
- エージェントは、受け取った指摘を自分でも確かめる。最初のレビューの指摘は、重さと直す案と一緒に人に示す。当たらないと考える指摘も消さず、そう考える理由を添えて示す (下の、人に渡すときも同じ)
- 最初のレビューの指摘と、人に返した指摘を直すかは人が決める (最初のレビューは、PR の方向を人が見る所だからである)。エージェントは、人の指示の後に直す。直したら (push のない、PR の本文だけの直しも含む)、人に渡す前に、同じように新しいレビューに、直した所とその周りをレビューさせる (前のレビューをしたものに続けて頼まない。自分の前の指摘に引きずられるため)
- 直した後のレビューの指摘は、エージェントが自分でも確かめて、次のように分ける。新しい指摘が出るたびに、直すかと次のレビューが要るかを人が判断しなくて済むようにするためである
  - 人に聞かずに直すもの: 直さないと誤りになるもので、直し方が1つに決まるもの (事実の誤り、コードと文の食い違い、直しで壊れたリンク、前の直しが及んでいない箇所など)。PR で書いた文や、その PR で人が決めたことと食い違う前からある文を、人が決めたことや事実に合わせる直しは、正本のファイルの中でもこちらに入る。直したら (push のない、PR の本文だけの直しも含む)、また新しいレビューに回す
  - 直さずに人に返すもの: 好みの範囲のもの、直し方が複数あるもの、人が決めたこと (policy、ロードマップの中身、ADR の判断、言葉の意味、その PR で人が決めた範囲や値など) を、決めたときと違う中身にするもの
- 次のどちらかで止めて、人に渡す。エージェントが直す指摘が出なくなったとき。人の指示の後から数えて、レビューが3回に届いたとき (そのとき残っている指摘は、人に返す)。人に返した指摘を人が直すと決めたら、その指示から数え直す
- 人に渡すときは、回したレビューの回数と、エージェントが直した指摘 (とそのコミット。本文だけの直しは、そう書く) と、人に返す指摘 (重さ、直す案、返す理由) を分けて示す
- 工場の PR には当てない。工場の PR は、工場の `review` のジョブが同じ観点でレビューする ([constraints-and-settings.md](brain/policy/constraints-and-settings.md) の「工場の AI のレビュー」)

## ブランチ運用

- デフォルトブランチ: `develop`
- リリースブランチ: `main`
- `develop` / `main` ともに ruleset で守る (PR 経由のマージ必須、必須のチェック11個 ([brain/policy/constraints-and-settings.md](brain/policy/constraints-and-settings.md) の品質)、人の承認1つ、force push・削除禁止)。人が1人の間は、人が管理者として承認だけを飛ばしてマージする。エージェントはマージしない
- 記録だけのブランチ: `brain-data`。工場の実行の記録などを置く。書くのは記録のワークフロー (記録の App) だけで、人もエージェントも PR を出さず、push もしない。ruleset で守る ([templates/rulesets/](templates/rulesets/README.md) の「記録だけのブランチを守る ruleset」)
- 作業は `develop` から作業ブランチを切り、`develop` へ PR を出す
  - PR の本文には、作業の Issue を `Issue: #<番号>` の行で示す (利用状況で、PR を作業の Issue につなぐため。[templates/brain/README.md](templates/brain/README.md#利用状況))。Issue を閉じる言葉 (`Closes` など) は使わない (Issue は、チェックボックスを埋めてから閉じる)。本文に Issue のチェックボックスを同じ文で写し、満たした項目を `[x]` にして根拠を書く。マージの後に、ワークフローが Issue のチェックボックスを埋め、残りがなければ閉じる (決まりは [templates/issue/README.md](templates/issue/README.md))
- マージの方式: 作業の PR (→ `develop`) は Squash、リリースの PR (`develop` → `main`) は Merge commit。Squash は PR 1つをコミット1つにして develop の履歴を読みやすくし、PR ごとに戻せるようにする。リリースを Squash にすると、main に develop にないコミットができ、次のリリースで同じ変更が差分に出続ける。ruleset とリポジトリの設定で守る ([templates/rulesets/](templates/rulesets/README.md)、[templates/repo-settings/](templates/repo-settings/README.md))。マージした作業ブランチは、リモートでは自動で消える
  - 手元のブランチは自動では消えない。Squash でマージするので、git はマージ済みと見なさず、`git branch -d` でも消えない。手元で動くエージェントは、人が PR をマージしたと伝えたら、develop に移って `make prune-branches` で消す。この操作は、develop への PR がマージ済みであることと、その PR の最後のコミットが手元のブランチの先頭と同じこと (push していないコミットがないこと) を gh で確かめてから消す
- コミットメッセージと PR のタイトルは `<type>: <description>` 形式 (feat, fix, refactor, docs, test, chore, perf, ci)。description は日本語で書く
  - 作業の PR: 作業ブランチのコミットメッセージと PR のタイトルを、この形式で書く。Squash でマージするので、develop に残るコミットの件名は PR のタイトルに、本文は作業ブランチのコミットメッセージになる
  - リリースの PR: タイトルは `chore: <マージする日 (JST)> のリリース` (例: `chore: 2027-01-02 のリリース`) にする。PR を作った日とマージする日がずれたら、マージの前にタイトルの日付を直す (main に残る件名の日付を、main に入った日とそろえる)。Merge commit でマージするので、main に残るコミットの件名は PR のタイトルに、本文は PR の本文になる (リポジトリの設定。[templates/repo-settings/](templates/repo-settings/README.md))。版の付け方を決めたら、タイトルに版を入れる形に直す

## ライセンス

Apache License 2.0
