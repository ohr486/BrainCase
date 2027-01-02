# BrainCase 自身に足す制約と設定

[constraints.md](../../docs/policy/constraints.md) の制約 (BrainCase を使うどのプロジェクトにも課すもの) に加えて、BrainCase 自身を作るときに守る制約と、変えた既定の値と、決めた設定の値を書く。

- この文書は BrainCase 自身の脳である ([脳の置き場所の ADR](../adr/2026-12-31-brain-location.md))
- CLAUDE.md が `@brain/policy/constraints-and-settings.md` の行で取り込むので、Claude Code は起動のたびに、CLAUDE.md と一緒にこの文書を読む
- policy なので、変えるのは人である。エージェントは変更を提案してよいが、反映には人の承認が要る
- 工場が効かせる値 (1回の実行の上限など) の実体は、エージェントが緩められないよう、守りの場所 (ワークフロー) に置く。ここには、置き場所と理由を書く

## 制約と設定

- 公開リポジトリには、組織の内部の情報を書かない (CLAUDE.md の「作業で守ること」)
- 月あたりのコストの上限 ([constraints.md](../../docs/policy/constraints.md) の A-10「上限を必ず設ける」と A-11「近づいたら知らせ、超えたら止める」): 人の席のサブスクリプションの月額 (工場が使う AI の席。席の料金は、まるごと工場の分として数える)。ほかは 0
  - 内訳: AI のサブスクリプションは席の月額。上限を超えた後に追加で請求される仕組み (usage credits など) は無効で、従量の課金は 0。GitHub Actions は public のリポジトリの間は無料。Amazon Bedrock とほかの SaaS は使っていない
  - 超えたら止める (constraints.md の A-11): 払う額は席の料金を超えない仕組みなので、料金の仕組みで守る。人が止めるときは、リポジトリの変数 `FACTORY_ENABLED` を外す (工場のワークフローが動かなくなる)
  - 近づいたら知らせる (constraints.md の A-11): お金では超えないが、席の使用量の上限は、人が手元で使う分と共有である。工場が使いすぎて人の作業が止まらないよう、人が週に1回、次を見る (席の持ち主の予定表に入れる)
    - 席の使用量 (AI のサービスの設定の画面): 上限にどこまで近いか。工場の見積もりの額では、これは分からない
    - 人が近いと見たら、工場の実行の記録 (記録だけのブランチの `brain/data/factory/agent_runs/`。[templates/brain/README.md](../../templates/brain/README.md) の「工場の実行の記録」) の見積もりの額 (`cost_usd`) で、工場がどれだけ使ったかを見る。月の合計は `make count-records` の結果の `cost` で見る (期間は UTC の時刻で、月の1日から次の月の1日まで。例: 1月は `FROM=2027-01-01T00:00:00Z TO=2027-02-01T00:00:00Z`)。記録のワークフローが記録しなかった実行は、記録に入らない (ログに notice が出る)。工場を止めるときは、上の `FACTORY_ENABLED` を外す
    - 自動で知らせる仕組みと、知らせる線 (いくらで知らせるか) は、記録に月の合計の額がたまってから決める (見直す条件)
  - 見直す条件: Bedrock、GitHub Actions の実行時間の料金、追加の課金のどれかを使うことになったとき (従量の上限の金額を決める)。工場の専用の席ができたとき。工場の実行の記録に、月の合計の額が数か月分たまったとき (自動で知らせる仕組みと、知らせる線を決める)
- 1回の実行の上限: [実行の上限の ADR](../adr/2026-12-29-run-limits.md) のとおり。ターン数 (`--max-turns`)、予算 (`--max-budget-usd`。Claude Code の見積もり)、時間 (step とジョブの `timeout-minutes`) の3つを課す。値は工場のワークフローの中に置き、変えるときはワークフローの PR で人がレビューし、ADR の「結果」に足す
- 工場の道具の安全: [道具の安全の ADR](../adr/2026-12-29-tool-safety.md) のとおり。許可リストの実体は、工場のワークフローと、その守りの Action (`.github/actions/factory-guard`。実装とレビューのジョブで共通) が書く managed settings (許可のモードは `acceptEdits`。許可のルールにないコマンドは止める)。managed settings は補助で、境界はランナーの仮想マシン、トークンの権限と期間、ruleset と人の承認に置く。外から入れる道具 (スキル、プラグイン、MCP サーバー) は L1 では入れない。使う Action はコミットの SHA で固定し、リポジトリの設定で使ってよい Action と SHA の固定を必須にする ([templates/repo-settings/](../../templates/repo-settings/README.md) のファイルを人が入れる。ワークフローに GitHub 以外の Action を足すときは、その一覧にも足す)。エージェントが起こすプロセスの環境から、AI への認証の情報を消す (`CLAUDE_CODE_SUBPROCESS_ENV_SCRUB=1` と、bubblewrap でのプロセスの分離)
- 工場の判断の処理: [工場の判断の ADR](../adr/2026-12-30-factory-decisions-in-elixir.md) のとおり、ワークフローの `run` から `app/` の Elixir に少しずつ移す。Elixir は GitHub に通信せず (トークンを渡さない)、やることを JSON で出し、ワークフローがそのとおりに GitHub を操作する。工場はいつも develop のコードで、エージェントとは別のジョブで判断する (同じジョブでは、エージェントが作業の場所の外に残したものから切り離せない)。工場の守りに当たるコード (`app/lib/brain_case/factory/`、`app/lib/mix/tasks/brain_case.factory.*`、`app/test/brain_case/factory/`。必須のチェックの判断をする文書のチェックのコード `app/lib/brain_case/docs/`、`app/lib/mix/tasks/brain_case.docs.*`、`app/test/brain_case/docs/` も含める) は、工場のエージェントに編集させず (守りの Action で禁止する)、ワークフローと同じく人がレビューする。守りのコードは、守りの場所の中のモジュールと標準のもの、依存だけを使う。移す作業は人か、手元で動くエージェントがする
- 本体のコードの組み立て方: [ソフトウェアアーキテクチャの ADR](../adr/2026-12-30-software-architecture.md) のとおり。1つの mix のプロジェクトで、機能ごとの名前空間 (`BrainCase.<機能>`) に分け、機能の外からは公開の API だけを呼ぶ。判断は純粋な関数 (プロセス、ファイル、ネットワーク、時計、乱数、環境変数、設定に触れない) に置き、外部とのやりとりと常駐の処理は外側 (Mix のタスク、プロセス) に置く。外のデータは境界で構造体にする。差し替えはまず引数で渡し、behaviour は引数では足りないときだけ作る。境界の機械の確かめは、条件を満たすまで入れない (ADR の「見直す条件」)
- 工場の GitHub App: `BrainCase-factory` (PR やコメントでは `braincase-factory[bot]`)。人が [templates/github-app/](../../templates/github-app/README.md) の手順で作り、このリポジトリだけに入れてある。App ID は `6445719`、Client ID は `Iv23ctYLQgynNdbBctMy` (秘密ではない)。秘密鍵は環境 `factory` のシークレット `FACTORY_APP_PRIVATE_KEY`、Client ID は同じ環境の変数 `FACTORY_APP_CLIENT_ID` に置いてある。環境 `factory` は `develop` からだけ使える
- 記録の App: `BrainCase-brain-data` (コミットでは `braincase-brain-data[bot]`)。記録のワークフローが、記録だけのブランチ (`brain-data`) に書くための App で、工場の App とは別にしてある。人が [templates/github-app/](../../templates/github-app/README.md) の「記録の App」の手順で作り、このリポジトリだけに入れてある。権限は Contents の書き込みと Metadata の読み取りだけ。App ID は `6491143`、Client ID は `Iv23li9kLdAmKGSa7ehh` (秘密ではない)。秘密鍵は環境 `brain-data` のシークレット `BRAIN_DATA_APP_PRIVATE_KEY`、Client ID は同じ環境の変数 `BRAIN_DATA_APP_CLIENT_ID` に置いてある。環境 `brain-data` は `develop` からだけ使い、記録を書くジョブのほかは使わない。記録のブランチの ruleset (作成と更新は記録の App だけ、force push と削除は誰も不可) は [templates/rulesets/](../../templates/rulesets/README.md) のとおりに入れてある
- 工場の AI への認証: 人の席のサブスクリプションのトークン。人が [templates/claude-token/](../../templates/claude-token/README.md) の手順で作り、環境 `factory` のシークレット `CLAUDE_CODE_OAUTH_TOKEN` に置く。期限の目安は 2027-12-29。2027-11-29 ごろに作り直す (作った人の予定表に入れる)
- 工場の AI のレビュー: 実装のジョブが PR を作ったら、同じワークフローの `review` のジョブが、新しいセッションで PR を読み、意見を PR に1つのコメントで書く (最初の行に `<!-- braincase:factory-review -->`)。[quality.md](../../docs/policy/quality.md) のとおり助言だけで、必須のチェックにせず、承認を出さない。指摘を工場が勝手に直すことはしない。人が工場の PR に `@braincase-factory` で始まるコメントで頼んだときだけ、修正のジョブ (`factory-fix.yml`) が直して push し、レビューをもう一度動かす (どの指摘を直すかは人が決める)。PR の本文の直しも頼める。中身の直しで本文の根拠や説明が合わなくなれば、エージェントが同じ実行で直す (根拠の文と説明だけ。`[x]` と `[ ]` の印は人が頼んだときだけ変える)。エージェントは新しい本文をファイルに書くだけで、ワークフローが Issue を閉じる言葉 (`Closes` など) がないことなどを確かめてから本文を書き換える (エージェントに `gh pr edit` は許さない)。レビューの観点は quality.md の「人のレビュー」を正本にする。指摘の当たり外れは、人がそのコメントを見て数える (数え方は、実行の記録ができたら決める)
- 工場の Issue のチェックボックス: 人が工場の PR を確かめて承認し、マージしたら、ワークフロー (`factory-merged.yml`。エージェントではない) が、PR の本文で `[x]` にした項目に当たる Issue のチェックボックスを埋める。残りがなければ Issue を完了で閉じる。工場の PR は、Issue を閉じる言葉 (`Closes` など) を使わず、Issue とはブランチの名前でつなぐ。エージェントには Issue の本文を書き換えさせない。CI が通ったことを含む項目は、必須のチェックを誰も飛ばせないので、マージを必須のチェックが通った印とみなし、エージェントが PR を作るときに `[x]` にする。必須ではない `links (external)` の結果は、人がマージの前に見る。決まりは [templates/issue/README.md](../../templates/issue/README.md)
- 工場のエージェントへの指示: [.github/factory/prompts/](../../.github/factory/prompts/README.md) に、ジョブごとに日本語で置く (`implement.md`、`fix.md`、`review.md`)。エージェントが編集できない `.github/` の下に置き、変えるときは人がレビューする (constraints.md の A-2: CI/CD の設定の変更は人がレビューする)。ワークフローは develop のファイルを作業の場所の外に写してから `--append-system-prompt-file` で渡す。上限の値とモデルはワークフローに置く
- 工場のモデル: Opus (`claude-opus-5-5`。工場のワークフローの `--model`)。変えるときは、実行の上限の ADR の値も見直す
- 自律度: 今は L1 (2026-12-31 から)。昇格と降格の条件は [autonomy.md](../../docs/policy/autonomy.md) の既定の値を使う
- 品質: [quality.md](../../docs/policy/quality.md) の既定の値を使う (カバレッジは全体の行で 90%)。品質ゲートの道具は [技術スタックの ADR](../adr/2026-12-28-tech-stack.md) のとおり。本番の API のエラーの割合の値は、本番の API ができたときに決める。品質ゲートと関係する設定は、次のとおり
  - 文書と秘密の情報: markdownlint、リンク切れのチェック、gitleaks (`.github/workflows/ci.yml`)。GitHub の secret scanning と push protection も有効にしておく
    - develop と main で必須のチェックにするのは `markdownlint`、`links (internal)` (リポジトリの中のリンク)、`gitleaks`、`docs size` の4つ。`links (external)` (外のサイトへのリンク) は、外のサイトの一時的な失敗でも落ちるため必須にせず、PR と週1回の実行で見張る。quality.md の既定 (リンク切れは必須) を、外のリンクの分だけ緩める
      - 見方: PR では、その PR で変えた Markdown のリンクだけを見る (結果は、人がマージの前に見る)。全体は週1回の実行と手で動かしたときに見る。週1回の実行で落ちたら Issue にする (`report links failure`。開いている同じ題の Issue があれば、コメントを足す)。develop と main への push では動かさない。変えていないファイルの外のサイトの一時的な失敗で、PR ごとに人が判断しなくて済むようにするためである
      - 除外 (`lychee.toml`) に足すのは、自動のアクセスを決まって断るサイト (403 など) の URL だけにする。一時的な失敗 (5xx、429、時間切れ) では足さず、受け入れにもしない (ずっと落ちているサイトに気づけなくなるため)
    - `docs size` (正本の文書の大きさと経緯の印の数と、出どころの書いていない番号。[quality.md の「文書の正本と記録」](../../docs/policy/quality.md#文書の正本と記録)) は、起動のたびに読む文書 (CLAUDE.md と、取り込むファイル) が 25,000 字を超えたときだけ落とす。毎回の実行で読む量と、読み飛ばしを抑えるため。値は `ci.yml` に置く。取り込みは、CLAUDE.md の中で行の全体を `@パス` にして書き、取り込んだ先のファイルでは取り込まない (チェックはこの形だけを数える。Claude Code は文の途中の `@パス` や、取り込んだ先の取り込みも読むので、ほかの形で書くと上限を抜けて読む量が増える)。ファイルごとの大きさと経緯の印は、知らせるだけにする (印は、決まりの文の中の言葉も数えてしまい、機械では経緯と分けられないため)
    - gitleaks は、公式の Action ではなく本体 (MIT) を CI で動かす。公式の Action は organization のリポジトリではライセンスキーを求める。今は個人のリポジトリなので要らないが、organization に移ったときにライセンスの条件に縛られないようにする
  - Elixir: `mix format --check-formatted`、`mix compile --warnings-as-errors`、`mix credo --strict`、Dialyzer (解析の結果 (PLT) はキャッシュする)、`mix test --cover --warnings-as-errors` (`.github/workflows/elixir.yml`)。種類ごとにジョブを分け、`elixir / format`、`elixir / compile`、`elixir / lint (credo)`、`elixir / types (dialyzer)`、`elixir / test` の5つにする。この5つを develop と main の必須のチェックにする。Dependabot security updates を有効にしておく (GitHub Actions の依存に効く)
    - PR で Elixir に関係するファイル (`app/`、`.github/actions/setup-elixir/`、`elixir.yml`) が変わらないときは、`elixir / changes` のジョブが見て、Elixir のジョブ (audit を含む6つ) を飛ばす。飛ばしたジョブは成功の扱いになり、必須のチェックを満たす (GitHub の文書で確かめた)。見るジョブが失敗したときは、飛ばさずに動かす。develop と main への push と、週に1回の実行では、いつも動く
    - 依存するライブラリの脆弱性: [依存の脆弱性の ADR](../adr/2026-12-29-dependency-vulnerabilities.md) のとおり。Dependabot の security updates と依存のグラフは Hex (mix) に対応していないので、CI の `elixir / audit` (`mix hex.audit`。Hex のセキュリティ勧告と取り下げ。PR、push、週に1回) で止め、Dependabot の version updates (`.github/dependabot.yml`、週に1回) で直接の依存を上げる。間接の依存は Dependabot が上げないので、週に1回の audit が落ちたら Issue が作られ、人かエージェントが `mix deps.update` の PR を出す。勧告や取り下げを無視するのは、品質ゲートを緩める変更 (理由を書き、PR で人が承認する)。`elixir / audit` も develop と main の必須のチェックに足す
  - 人の承認とブランチの守り: develop と main で、人の承認を1つ必須にする (main はリリースの PR だけが入るが、承認やチェックを飛ばして入れる穴を残さないため、develop とそろえる)
    - develop と main は、ruleset を2つに分けて守る (古い形のブランチ保護は使わない)。ruleset は [templates/rulesets/](../../templates/rulesets/README.md) の JSON を、人が gh (REST API) か GitHub の画面で入れる。`develop と main: 必須のチェック` は、PR を必須にし、上の必須のチェック10個 (出どころは GitHub Actions に限る) と、force push と削除の禁止を課す。誰も飛ばせない。`develop と main: 人の承認` は、人の承認を1つ必須にする (新しい push で前の承認は外れる)。管理者だけが、PR のときに飛ばせる。ほかに、マージの方式を決める ruleset をブランチごとに足す (`develop: マージの方式` は Squash だけ、`main: マージの方式` は Merge commit だけ。誰も飛ばせない。理由は templates/rulesets/ の README)
    - 分ける理由: ruleset のルールは合わさって効き、飛ばせる人は ruleset ごとに決まる。そのため、承認を飛ばしても、必須のチェックは飛ばせない。GitHub の文書には直接の記述がないので、入れた後に、管理者でも必須のチェックは飛ばせないことを試して確かめた (確かめ方は [templates/rulesets/](../../templates/rulesets/README.md))
    - 承認は人のものに限る: AI のレビューはコメントだけにして承認を出さない。GitHub Actions に PR の作成と承認を許すリポジトリの設定は、無効にしてある
    - 人が1人の間は、人が出した PR を、必須のチェックが通ったことを確かめてから、管理者として承認を飛ばしてマージする。PR をマージするのは人で、エージェントはマージしない
    - プロジェクトの `.claude/settings.json` で、エージェントに次を禁止する。工場のワークフローでも、エージェントに許す道具から同じ操作を外す
      - `gh pr merge`
      - マージを呼ぶ `gh api` (`merge` か `Merge` を含むもの)。読むだけの呼び出しや、本文に merge を含む書き込み (コメントなど) も止まる。マージできるかは `gh pr view --json mergeStateStatus` で見る
      - `gh pr review` と、承認を出す `gh api` (`APPROVE` を含むもの)。エージェントのレビューの意見は `gh pr comment` で書く
    - この禁止は、Claude Code がコマンドの文字列で照らすだけで、別の形で呼べば抜けられる (Claude Code の文書が、歯止めにならないと書いている)。歯止めは ruleset で、道具の制限は補助である
  - 組織の内部の情報のチェックは、照らし合わせる言葉の一覧を公開リポジトリに置かない形で、仕組みを別に考える。今はまだ作らない。作るときは、言葉の一覧をリポジトリのシークレットに置き、CI で照らし合わせる
