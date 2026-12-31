# CLAUDE.md

## プロジェクト概要

BrainCase は、**Software Factory** および **Dark Software Factory** を実現するためのシステム/ツール群である。

- **Software Factory**: 要件定義・設計・実装・テスト・レビュー・リリース・運用 (効果の測定と、学びを次の課題に戻すことを含む) といったソフトウェア開発の工程を、AI エージェントとツールのパイプラインとして体系化・自動化し、再現性のある形でソフトウェアを生産する仕組み。
- **Dark Software Factory**: 消灯した無人工場 (lights-out factory) のように、人間が工程に介在せず、エージェントが自律的に開発サイクルを回し続ける状態。人間は目標・制約・品質基準の設定と、結果の監督に役割を限定する。

本リポジトリのコード・ツールは、この 2 つを段階的に実現することを目的とする。

## 開発ガイド: 判断の基準 (policy)

`docs/policy/` (全チームに共通の線と既定の値。ケース) と `brain/policy/` (BrainCase というプロダクト自身の policy。脳) の文書は、このプロジェクトの開発ガイドである。作業を始める前に、まずこれらを読む。

- [brain/policy/mvv.md](brain/policy/mvv.md): ミッション・ビジョン・バリュー
- [brain/policy/persona.md](brain/policy/persona.md): 誰のために作るか (主要・副次・反ペルソナと、要件がぶつかったときの優先順位)
- [brain/policy/positioning.md](brain/policy/positioning.md): 競合と何をそろえ、何を独自にするか (機能を判定する枠組みと、その判定)
- [brain/policy/non-goals.md](brain/policy/non-goals.md): 将来も扱わない領域と、自分では作らず部品に任せる領域 (自前で作ることを考える条件)
- [docs/policy/constraints.md](docs/policy/constraints.md): どのチームのプロダクトにも課す、越えてはいけない線 (常に守る線と今の段階の線、高リスクの定義)
- [docs/policy/autonomy.md](docs/policy/autonomy.md): 自律度の段階 (L0〜L4)、昇格と降格の条件、今の段階の線を外す段階
- [docs/policy/quality.md](docs/policy/quality.md): 品質基準 (何を品質とするか、品質ゲートで止めるもの、人のレビューで見ること、品質の測り方)

### policy を読み直すとき

次のときは、作業の途中でも policy の文書を読み直す。

- 機能を提案する前
- 修正の影響範囲を見積もるとき
- 判断に迷ったとき
- 言葉の意味に迷ったとき (用語集を見る。ない言葉や、意味の違う使い方を見つけたら、足すか直す PR を出す。言葉の意味を変える直しは、人に確かめてから出す)

### 機能を足すか削るかを判断するとき

1. [docs/policy/constraints.md](docs/policy/constraints.md) (越えてはいけない線) に反しないかを確かめる
2. [brain/policy/non-goals.md](brain/policy/non-goals.md) の non-goal と、広げたくなりやすい領域の線に当たらないかを確かめる。当たるなら作業せず、どれに当たるかを示して人に返す
3. [brain/policy/mvv.md](brain/policy/mvv.md) のバリューを、**1位から順に**照らし合わせる
4. 照らし合わせた結果 (どのバリューに照らして、どう判断したか) を提案に添えてから提案する

### 判断が割れたときの優先順位

1. **[constraints.md](docs/policy/constraints.md)** (越えてはいけない線): バリューの順位と関係なく守る
2. **[クオリティ](docs/policy/quality.md)**: すべてのバリューの前提
3. **non-goals.md** (扱わない領域): バリューより優先する。越えるときは人に回す
4. **バリュー**: mvv.md に書いた順で優先する

### policy の変更

`docs/policy/` と `brain/policy/` の文書を変更できるのは人だけ。エージェントは変更を提案してよいが、反映には人の承認が必要。

## 仕様 (spec)

- [docs/spec/glossary.md](docs/spec/glossary.md): 用語集 (言葉の意味と、間違えやすい言葉との違い)。言葉の意味に迷ったときに読む。エージェントは言葉を足したり直したりする PR を出してよい (マージするのは人)。言葉の意味を変える直しは、人に確かめてから出す
- [docs/spec/factory-states.md](docs/spec/factory-states.md): 工場が扱う Issue と PR の状態と、ラベルの遷移 (どのきっかけで、だれが、どのワークフローで変えるか)。工場のワークフローのラベルの扱いを変える PR は、この文書も一緒に直す
- 要件とユーザーストーリーも、ここにまとめていく (まだない)

## 計画 (plan)

- [brain/plan/roadmap.md](brain/plan/roadmap.md): BrainCase 自身のマイルストーン、今はやらない領域と見直す条件、見直しの時期。機能を提案する前と、作業の優先順位を決めるときに読む。進み具合の更新 (終わった印と、終わった日) はエージェントが PR で出してよいが、マイルストーンの中身、順番、予定の時期を変えるのは人が決める

## 作業で守ること

- Issue や PR で決まった判断は、閉じる前に `docs/` か `brain/` の文書 (ADR や policy) に移す。Issue や PR は埋もれるため、長く残す場所にしない
- 設計の判断のうち、部品の選定、自前で作るかどうか、実行基盤と技術スタック、脳の置き場所、後から変えるのにコストがかかる構成は、[templates/adr/README.md](templates/adr/README.md) の書き方で ADR にし、`brain/adr/` に置く。どの ADR も PR で人が承認する (自前で作るかの判断の条件は [non-goals.md](brain/policy/non-goals.md))。ADR に当たらない小さな設計の判断は、理由をその判断が効く場所 (コードや、関係する文書) に残す。PR の説明だけに残さない
- Issue は、テンプレート ([templates/issue/README.md](templates/issue/README.md)) から作る。白紙の Issue は作らず、質問や相談は Discussions に書く。CLI や API で作るときも、フォームと同じ見出しで本文を書き、必須の欄を埋める (欠けていると、`.github/workflows/issue-check.yml` が `needs:template` ラベルとコメントで知らせる。直すと外れる)。`factory:ready` ラベルは、人が中身を確かめてから付ける。付けてよいのは、作業者 (誰がやるか。テンプレートの必須の欄で、`worker:*` のラベルになる) が工場 (`worker:factory`) の Issue だけ (基準は templates/issue/README.md の「作業者」。ほかの Issue では工場が止めて外す)。終わりの条件と完了の定義のチェックボックスがすべて埋まっていることを、完了の条件にする (当てはまらない項目は「→ 該当なし」と理由を書いて埋める。埋めずに完了で閉じると、`.github/workflows/issue-checklist.yml` が開き直し、`needs:checklist` ラベルとコメントで知らせる)
- 成果物の品質に影響する知識は、リポジトリに置く。個人の memory には、品質に影響しない好みだけを置く
- 本リポジトリは public である。Issue・PR・コメント・文書には、組織の内部の情報を一般化して書く

### BrainCase 自身に足す線

[constraints.md](docs/policy/constraints.md) の線 (全チームに課すもの) に加えて、BrainCase 自身を作るときは次を守る。BrainCase の脳の置き場所が決まるまでは、ここに置く。

- 公開リポジトリには、組織の内部の情報を書かない (上の「作業で守ること」)
- 月あたりのコストの上限 (A-10、A-11): 人の席のサブスクリプションの月額 (工場が使う AI の席。席の料金は、まるごと工場の分として数える)。ほかは 0 (2026-12-29 に決めた)
  - 内訳: AI のサブスクリプションは席の月額。上限を超えた後に追加で請求される仕組み (usage credits など) は無効で、従量の課金は 0 (2026-12-29 に人が確かめた)。GitHub Actions は public のリポジトリの間は無料。Amazon Bedrock とほかの SaaS は使っていない
  - 超えたら止める (A-11): 払う額は席の料金を超えない仕組みなので、料金の仕組みで守る。人が止めるときは、リポジトリの変数 `FACTORY_ENABLED` を外す (工場のワークフローが動かなくなる)
  - 近づいたら知らせる (A-11): お金では超えないが、席の使用量の上限は、人が手元で使う分と共有である。工場が使いすぎて人の作業が止まらないよう、工場の実行の見積もりの額 (`total_cost_usd`、実行のログにある) を人が週に1回見る。Step 4 の実行の記録ができたら、月の合計を数えて自動で知らせる
  - 見直す条件: Bedrock、GitHub Actions の実行時間の料金、追加の課金のどれかを使うことになったとき (従量の上限の金額を決める)。工場の専用の席ができたとき
- 1回の実行の上限: [実行の上限の ADR](brain/adr/2026-12-29-run-limits.md) のとおり。ターン数 (`--max-turns`)、予算 (`--max-budget-usd`。Claude Code の見積もり)、時間 (step とジョブの `timeout-minutes`) の3つを課す。値は工場のワークフローの中に置き、変えるときはワークフローの PR で人がレビューし、ADR の「結果」に足す
- 工場の道具の安全: [道具の安全の ADR](brain/adr/2026-12-29-tool-safety.md) のとおり。許可リストの実体は、工場のワークフローと、その守りの Action (`.github/actions/factory-guard`。実装とレビューのジョブで共通) が書く managed settings (許可のモードは `acceptEdits`。許可のルールにないコマンドは止める)。managed settings は補助で、境界はランナーの仮想マシン、トークンの権限と期間、ruleset と人の承認に置く。外から入れる道具 (スキル、プラグイン、MCP サーバー) は L1 では入れない。使う Action はコミットの SHA で固定し、リポジトリの設定で使ってよい Action と SHA の固定を必須にする ([templates/repo-settings/](templates/repo-settings/README.md) のファイルを人が入れる。ワークフローに GitHub 以外の Action を足すときは、その一覧にも足す)。エージェントが起こすプロセスの環境から、AI への認証の情報を消す (`CLAUDE_CODE_SUBPROCESS_ENV_SCRUB=1` と、bubblewrap でのプロセスの分離)
- 工場の判断の処理: [工場の判断の ADR](brain/adr/2026-12-30-factory-decisions-in-elixir.md) のとおり、ワークフローの `run` から `app/` の Elixir に少しずつ移す。Elixir は GitHub に通信せず (トークンを渡さない)、やることを JSON で出し、ワークフローがそのとおりに GitHub を操作する。工場はいつも develop のコードで、エージェントとは別のジョブで判断する (同じジョブでは、エージェントが作業の場所の外に残したものから切り離せない)。工場の守りに当たるコード (`app/lib/brain_case/factory/`、`app/lib/mix/tasks/brain_case.factory.*`、`app/test/brain_case/factory/`) は、工場のエージェントに編集させず (守りの Action で禁止する)、ワークフローと同じく人がレビューする。守りのコードは、守りの場所の中のモジュールと標準のもの、依存だけを使う。移す作業は人か、手元で動くエージェントがする
- 本体のコードの組み立て方: [ソフトウェアアーキテクチャの ADR](brain/adr/2026-12-30-software-architecture.md) のとおり。1つの mix のプロジェクトで、機能ごとの名前空間 (`BrainCase.<機能>`) に分け、機能の外からは公開の API だけを呼ぶ。判断は純粋な関数 (プロセス、ファイル、ネットワーク、時計、乱数、環境変数、設定に触れない) に置き、外部とのやりとりと常駐の処理は外側 (Mix のタスク、プロセス) に置く。外のデータは境界で構造体にする。差し替えはまず引数で渡し、behaviour は引数では足りないときだけ作る。境界の機械の確かめは、条件を満たすまで入れない (ADR の「見直す条件」)
- 工場の GitHub App: `BrainCase-factory` (PR やコメントでは `braincase-factory[bot]`)。2026-12-29 に人が [templates/github-app/](templates/github-app/README.md) の手順で作り、このリポジトリだけに入れた。App ID は `6445719`、Client ID は `Iv23ctYLQgynNdbBctMy` (秘密ではない)。秘密鍵は環境 `factory` のシークレット `FACTORY_APP_PRIVATE_KEY`、Client ID は同じ環境の変数 `FACTORY_APP_CLIENT_ID` に置いた。環境 `factory` は `develop` からだけ使える
- 工場の AI への認証: 人の席のサブスクリプションのトークン。2026-12-29 に人が [templates/claude-token/](templates/claude-token/README.md) の手順で作り、環境 `factory` のシークレット `CLAUDE_CODE_OAUTH_TOKEN` に置いた。期限の目安は 2027-12-29 (作った日の1年後)。2027-11-29 ごろに作り直す (作った人の予定表に入れる)
- 工場の AI のレビュー: 実装のジョブが PR を作ったら、同じワークフローの `review` のジョブが、新しいセッションで PR を読み、意見を PR に1つのコメントで書く (最初の行に `<!-- braincase:factory-review -->`)。[quality.md](docs/policy/quality.md) のとおり助言だけで、必須のチェックにせず、承認を出さない。指摘を工場が勝手に直すことはしない。人が工場の PR に `@braincase-factory` で始まるコメントで頼んだときだけ、修正のジョブ (`factory-fix.yml`) が直して push し、レビューをもう一度動かす (どの指摘を直すかは人が決める)。PR の本文の直しも頼める。中身の直しで本文の根拠や説明が合わなくなれば、エージェントが同じ実行で直す (根拠の文と説明だけ。`[x]` と `[ ]` の印は人が頼んだときだけ変える。#91)。エージェントは新しい本文をファイルに書くだけで、ワークフローが Issue を閉じる言葉 (`Closes` など) がないことなどを確かめてから本文を書き換える (エージェントに `gh pr edit` は許さない。#58)。レビューの観点は quality.md の「人のレビュー」を正本にする。指摘の当たり外れは、人がそのコメントを見て数える (数え方は、実行の記録ができたら決める)。2026-12-29 に人が決めた
- 工場の Issue のチェックボックス: 人が工場の PR を確かめて承認し、マージしたら、ワークフロー (`factory-merged.yml`。エージェントではない) が、PR の本文で `[x]` にした項目に当たる Issue のチェックボックスを埋める。残りがなければ Issue を完了で閉じる。工場の PR は、Issue を閉じる言葉 (`Closes` など) を使わず、Issue とはブランチの名前でつなぐ。エージェントに Issue の本文を書き換えさせないことは変えない。CI が通ったことを含む項目は、必須のチェックを誰も飛ばせないので、マージを必須のチェックが通った印とみなし、エージェントが PR を作るときに `[x]` にする。必須ではない `links (external)` の結果は、人がマージの前に見る (#82)。決まりは [templates/issue/README.md](templates/issue/README.md)。2026-12-30 に人が決めた (#54、#82)
- 工場のエージェントへの指示: [.github/factory/prompts/](.github/factory/prompts/README.md) に、ジョブごとに日本語で置く (`implement.md`、`fix.md`、`review.md`)。エージェントが編集できない `.github/` の下に置き、変えるときは人がレビューする (A-2)。ワークフローは develop のファイルを作業の場所の外に写してから `--append-system-prompt-file` で渡す。上限の値とモデルはワークフローに置く。2026-12-29 に人が決めた (#48)
- 工場のモデル: Opus (`claude-opus-5-5`。工場のワークフローの `--model`)。2026-12-29 に人が決めた。変えるときは、実行の上限の ADR の値も見直す
- 自律度: 今は L1 (2026-12-31 に人が L0 から上げた。L0 → L1 の条件の「品質ゲートの CI と Issue テンプレートが整う」を満たし、仮の工場 (#2 の Step 3) が動いたため)。昇格と降格の条件は [autonomy.md](docs/policy/autonomy.md) の既定の値を使う
- 品質: [quality.md](docs/policy/quality.md) の既定の値を使う (カバレッジは全体の行で 90%)。品質ゲートの道具は [技術スタックの ADR](brain/adr/2026-12-28-tech-stack.md) のとおり。本番の API のエラーの割合の値は、本番の API ができたときに決める。品質ゲートと関係する設定は、次の順で入れる
  - すぐ入れる: markdownlint、リンク切れのチェック、gitleaks (`.github/workflows/ci.yml`)。GitHub の secret scanning と push protection も有効にしておく
    - develop と main で必須のチェックにするのは `markdownlint`、`links (internal)` (リポジトリの中のリンク)、`gitleaks` の3つ。`links (external)` (外のサイトへのリンク) は、外のサイトの一時的な失敗でも落ちるため必須にせず、PR と週1回の実行で見張る。quality.md の既定 (リンク切れは必須) を、外のリンクの分だけ緩める
    - gitleaks は、公式の Action ではなく本体 (MIT) を CI で動かす。公式の Action は organization のリポジトリではライセンスキーを求める (2026-12-28 に公式の README で確かめた)。今は個人のリポジトリなので要らないが、organization に移ったときにライセンスの条件に縛られないようにする
  - Elixir のプロジェクトを作ったら入れる: `mix format --check-formatted`、`mix compile --warnings-as-errors`、`mix credo --strict`、Dialyzer (解析の結果 (PLT) はキャッシュする)、`mix test --cover --warnings-as-errors` (`.github/workflows/elixir.yml`)。種類ごとにジョブを分け、`elixir / format`、`elixir / compile`、`elixir / lint (credo)`、`elixir / types (dialyzer)`、`elixir / test` の5つにする。人がこの5つを develop と main の必須のチェックに足し、Dependabot security updates を有効にした (2026-12-29。GitHub Actions の依存に効く)
    - PR で Elixir に関係するファイル (`app/`、`.github/actions/setup-elixir/`、`elixir.yml`) が変わらないときは、`elixir / changes` のジョブが見て、Elixir のジョブ (audit を含む6つ) を飛ばす。飛ばしたジョブは成功の扱いになり、必須のチェックを満たす (GitHub の文書で確かめた)。見るジョブが失敗したときは、飛ばさずに動かす。develop と main への push と、週に1回の実行では、今までどおり動く (#47)
    - 依存するライブラリの脆弱性: [依存の脆弱性の ADR](brain/adr/2026-12-29-dependency-vulnerabilities.md) のとおり。Dependabot の security updates と依存のグラフは Hex (mix) に対応していないので、CI の `elixir / audit` (`mix hex.audit`。Hex のセキュリティ勧告と取り下げ。PR、push、週に1回) で止め、Dependabot の version updates (`.github/dependabot.yml`、週に1回) で直接の依存を上げる。間接の依存は Dependabot が上げないので、週に1回の audit が落ちたら Issue が作られ、人かエージェントが `mix deps.update` の PR を出す。勧告や取り下げを無視するのは、品質ゲートを緩める変更 (理由を書き、PR で人が承認する)。`elixir / audit` も develop と main の必須のチェックに足す
  - 工場を初めて動かす前 (#2 の Step 3): develop と main で、人の承認を1つ必須にする (main はリリースの PR だけが入るが、承認やチェックを飛ばして入れる穴を残さないため、develop とそろえる)。2026-12-29 に入れた
    - develop と main は、ruleset を2つに分けて守る (古い形のブランチ保護は外した)。ruleset は [templates/rulesets/](templates/rulesets/README.md) の JSON を、人が gh (REST API) か GitHub の画面で入れる。`develop と main: 必須のチェック` は、PR を必須にし、上の必須のチェック9つ (出どころは GitHub Actions に限る) と、force push と削除の禁止を課す。誰も飛ばせない。`develop と main: 人の承認` は、人の承認を1つ必須にする (新しい push で前の承認は外れる)。管理者だけが、PR のときに飛ばせる。ほかに、マージの方式を決める ruleset をブランチごとに足す (`develop: マージの方式` は Squash だけ、`main: マージの方式` は Merge commit だけ。誰も飛ばせない。理由は templates/rulesets/ の README)
    - 分ける理由: ruleset のルールは合わさって効き、飛ばせる人は ruleset ごとに決まる。そのため、承認を飛ばしても、必須のチェックは飛ばせない。GitHub の文書には直接の記述がないため、入れた後に確かめた: 必須のチェックが落ちた試しの PR (#29) は、管理者でもマージできなかった。API の `current_user_can_bypass` も、管理者が飛ばせるのは `人の承認` の PR のときだけで、`必須のチェック` は飛ばせないと示した
    - 承認は人のものに限る: AI のレビューはコメントだけにして承認を出さない。GitHub Actions に PR の作成と承認を許すリポジトリの設定は、無効にしてある
    - 人が1人の間は、人が出した PR を、必須のチェックが通ったことを確かめてから、管理者として承認を飛ばしてマージする。PR をマージするのは人で、エージェントはマージしない
    - プロジェクトの `.claude/settings.json` で、エージェントに次を禁止する。工場のワークフローでも、エージェントに許す道具から同じ操作を外す
      - `gh pr merge`
      - マージを呼ぶ `gh api` (`merge` か `Merge` を含むもの)。読むだけの呼び出しや、本文に merge を含む書き込み (コメントなど) も止まる。マージできるかは `gh pr view --json mergeStateStatus` で見る
      - `gh pr review` と、承認を出す `gh api` (`APPROVE` を含むもの)。エージェントのレビューの意見は `gh pr comment` で書く
    - この禁止は、Claude Code がコマンドの文字列で照らすだけで、別の形で呼べば抜けられる (Claude Code の文書が、歯止めにならないと書いている)。歯止めは ruleset で、道具の制限は補助である
  - 組織の内部の情報のチェックは、照らし合わせる言葉の一覧を公開リポジトリに置かない形で、仕組みを別に考える。今はまだ作らない。作るときは、言葉の一覧をリポジトリのシークレットに置き、CI で照らし合わせる (2026-12-30 に人が決めた)

## 現状

- 初期段階。技術スタックは Elixir ([技術スタックの ADR](brain/adr/2026-12-28-tech-stack.md))。Elixir のプロジェクトは `app/` に置く (`app/mix.exs`、`app/lib/`、`app/test/`)。リポジトリの直下には置かない
- Erlang/OTP と Elixir の版は `app/.tool-versions` で固定する (CI と、手元のコンテナのイメージがそろえる)。手元での作業は、下の「手元での作業」のとおり docker compose と make で行う

| ディレクトリ | 内容 |
|---|---|
| `app/` | BrainCase 本体の Elixir のプロジェクト (`lib/` にコード、`test/` にテスト) |
| `docs/policy/` | 長く変わらない判断の基準 (policy) のうち、全チームに共通の線と既定の値 (constraints、autonomy、quality。ケース) |
| `brain/` | BrainCase 自身の脳 ([脳の置き場所の ADR](brain/adr/2026-12-31-brain-location.md)) |
| `brain/policy/` | BrainCase というプロダクト自身の policy (mvv、persona、positioning、non-goals) |
| `brain/policy/draft/` | policy と計画を決めた経緯の記録 (インタビュー、解消した矛盾) |
| `docs/spec/` | 仕様。要件、ユーザーストーリー、用語集、工場の Issue と PR の状態 |
| `brain/plan/` | 頻繁に更新する計画 (ロードマップ) |
| `brain/adr/` | BrainCase 自身の設計判断の記録 (ADR) と、その一覧。ADR を決める前の調査のメモは `brain/adr/research/` |
| `templates/prompts/` | 共通で使えるプロンプトのテンプレート |
| `templates/adr/` | ADR の書き方とテンプレート (全チームに共通) |
| `templates/issue/` | Issue テンプレートの正本 (全チームに共通)。BrainCase 自身の写しは `.github/ISSUE_TEMPLATE/` |
| `templates/rulesets/` | develop と main を守る GitHub の ruleset (JSON。全チームに共通)。人が gh (REST API) か GitHub の画面で入れる |
| `templates/github-app/` | 工場のエージェントが GitHub で名乗る App の作り方 (runbook) と設定の値 (全チームに共通)。App と秘密鍵は人が作る |
| `templates/repo-settings/` | リポジトリの設定 (マージの方式、マージ後のブランチの削除、GitHub Actions の権限) の JSON (全チームに共通)。人が gh (REST API) で入れる |
| `templates/labels/` | 工場と Issue の仕組みが使うラベル (`type:*`、`needs:*`、`factory:*`、`worker:*`) の名前、色、説明の JSON (全チームに共通)。人が gh で入れる |
| `templates/claude-token/` | 工場のエージェントが Claude のサブスクリプションで動くためのトークンの作り方 (runbook。全チームに共通)。トークンは人が作り、人がシークレットに置く |

### 手元での作業 (docker compose と make)

手元での作業は、次の方針で行う。人もエージェントも同じにする。

- Elixir、iex、mix を手元で直接動かさない。docker compose (`compose.yaml`) のコンテナの中で動かす。コンテナのイメージは `app/Dockerfile` で、Erlang/OTP と Elixir の版は `app/.tool-versions` とそろえる (ずれていたら CI の `elixir / ...` のジョブが落ちる)
- 操作は、リポジトリの直下の `Makefile` から `make` で行う。`docker compose` を直接叩かない。足りない操作があれば、`Makefile` に足す
- 文書のチェック (Markdown の書式、リンク、秘密の情報) も、CI と同じ版の道具をコンテナで動かす (`make docs-check`)
- 手元で必要なのは、Docker (compose を含む) と make だけである
- 工場のエージェント (GitHub Actions のランナーで動く) は、この方針の例外である。ランナーでは docker compose を使わず、mix を直接動かす。文書のチェックの道具は入れておらず、必須のチェックに任せる。手元の確かめは変更の種類で分け、`app/` の下を変えたときだけ mix の品質ゲートを通す (やり方は [.github/factory/prompts/](.github/factory/prompts/README.md) の指示)。2026-12-30 に人が決めた (#87)

| 操作 | コマンド |
|---|---|
| 操作の一覧 | `make help` |
| 最初に一度だけ (コンテナを作り、依存を入れる) | `make setup` |
| iex を開く | `make iex` |
| テスト | `make test` |
| BrainCase の版を出す (`mix brain_case.version`。使い方は `mix brain_case.version --help`) | `make version` |
| CI (`elixir.yml`) と同じ品質ゲート (format、`--warnings-as-errors`、`credo --strict`、Dialyzer、依存の脆弱性、テストとカバレッジ) | `make check` |
| 依存するライブラリの脆弱性 (Hex のセキュリティ勧告) と、取り下げられた依存 | `make audit` |
| コードの書式を直す | `make format` |
| 文書のチェック (`ci.yml` と同じもの。外のリンクは `make links-external`) | `make docs-check` |
| コンテナと、依存とビルドの結果を消す | `make clean` |

人と、手元で動くエージェント (Claude Code など) は、PR を出す前に、`make check` と `make docs-check` を通す (工場のエージェントは上の例外のとおり)。

## ブランチ運用

- デフォルトブランチ: `develop`
- リリースブランチ: `main`
- `develop` / `main` ともに ruleset で守る (PR 経由のマージ必須、必須のチェック9つ (「BrainCase 自身に足す線」の品質)、人の承認1つ、force push・削除禁止)。人が1人の間は、人が管理者として承認だけを飛ばしてマージする。エージェントはマージしない
- 作業は `develop` から作業ブランチを切り、`develop` へ PR を出す
- マージの方式: 作業の PR (→ `develop`) は Squash、リリースの PR (`develop` → `main`) は Merge commit。Squash は PR 1つをコミット1つにして develop の履歴を読みやすくし、PR ごとに戻せるようにする。リリースを Squash にすると、main に develop にないコミットができ、次のリリースで同じ変更が差分に出続ける。ruleset とリポジトリの設定で守る ([templates/rulesets/](templates/rulesets/README.md)、[templates/repo-settings/](templates/repo-settings/README.md))。マージした作業ブランチは自動で消える
- コミットメッセージは `<type>: <description>` 形式 (feat, fix, refactor, docs, test, chore, perf, ci)

## ライセンス

Apache License 2.0
