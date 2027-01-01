# L1 の工場の道具の安全を、managed settings の許可リスト、Action の許可リストと SHA の固定、認証の情報の消去で守る

## 状態と日付

- 状態: 承認
- 提案した日: 2026-12-29
- 承認した日: 2026-12-29 (#33)
- 置き換えた先: —

## 背景

[constraints.md](../../docs/policy/constraints.md) の A-5 は、許可リストにない道具 (スキル、プラグイン、MCP サーバーなど) を使わないこと、足すときは AI が検査してから人が承認することを求めている。許可リストの仕組みには、少なくとも次の3つの段を置く。

- 導入前の検査
- 実行時の強制 (許可リストにないものを遮断する)
- 更新やすり替えの検出

[実行基盤の ADR](2026-12-28-execution-platform.md) は、次の3つを、この ADR (道具の安全の部品の ADR) に回した。工場を初めて動かす前にそろえる線の1つである ([Issue #2](https://github.com/ohr486/BrainCase/issues/2) の Step 3)。

1. 道具の許可リストの仕組み (A-5)
2. ワークフローで使ってよい Action の許可リストの仕組み
3. 認証の情報を、エージェントのプロセスから技術的に切り離す方法

この ADR で決めるのは、L1 の工場 (GitHub Actions で動く Claude Code の公式の Action) の分だけである。人が手元で使う Claude Code (L0) は、人がその場で見ているので、この ADR では扱わない。

候補の部品は、[positioning の調査メモの調査2](../policy/draft/positioning-research.md) で調べてある。

### 確かめたこと (2026-12-29)

公式の文書と Action のソースで確かめた。Action は v1.0.298 (コミット `bbf0250c9672175517039bce8e01e0ec1dfc7b23`) を見た。

**Claude Code の managed settings** ([managed settings の文書](https://code.claude.com/docs/en/managed-settings)、[設定の文書](https://code.claude.com/docs/en/settings))

- Linux では `/etc/claude-code/managed-settings.json` に置く。「ほかのどの段より上に効き、ユーザー、プロジェクト、ローカル、`--settings` の値では上書きできない (セキュリティに関わるいくつかの例外を除く)」。読めない managed settings があると、Claude Code は起動しない
- 文書は、その機械の管理者なら managed settings そのものを書き換えられるとも書いている。GitHub が用意するランナーでは、ジョブの中のコマンドは管理者の権限を持てる
- 道具を絞るキーがある
  - `allowManagedPermissionRulesOnly`: ユーザー、プロジェクト、ローカルの設定と `--allowedTools` の許可のルールを効かなくし、managed settings のルールだけにする。ただし `WebFetch(domain:...)` と `Edit` の許可のルールは、ほかの段からも足せる
  - `allowedMcpServers` と `allowManagedMcpServersOnly`: MCP サーバーを許可リストに限る ([managed MCP の文書](https://code.claude.com/docs/en/managed-mcp))。ただし、名前 (`serverName`) での照合は「セキュリティの制御ではない」と書かれている
  - `strictKnownMarketplaces` (`[]` で公式も含めすべての marketplace を止める)、`disableSideloadFlags` (`--plugin-dir` や `--agents` などを拒む) ([プラグインの組織での管理の文書](https://code.claude.com/docs/en/plugins/org))
  - `allowManagedHooksOnly` (hook を managed のものに限る)、`strictPluginOnlyCustomization` (ユーザーとプロジェクトのスキル、エージェント、hook、MCP サーバーを止める)
- `DISABLE_AUTOUPDATER` で、Claude Code とプラグインの自動の更新を止められる ([環境変数の文書](https://code.claude.com/docs/en/env-vars))
- Action は、Claude Code を Agent SDK として入れる。版は Action のロックファイル (`bun.lock`) で決まっていて、v1.0.298 では `@anthropic-ai/claude-agent-sdk@0.3.337` である。Action をコミットの SHA で固定すれば、Claude Code の版も決まる

**GitHub が用意するランナー** ([GitHub が用意するランナーの文書](https://docs.github.com/en/actions/reference/runners/github-hosted-runners))

- Linux のランナーは「パスワードなしの `sudo` で動く」と書かれている。Docker も入っていて、ジョブから使える (Docker を使えれば、root と同じことができる)
- そのため、エージェントに実装とテストのためのコマンド (`make`、`mix test` など) を許すと、エージェントが書き換えた Makefile やテストのコードを通じて、許可のルールにないコマンドも動き、root のファイル (managed settings を含む) も書き換えられる

**Bash のサンドボックス** ([サンドボックスの文書](https://code.claude.com/docs/en/sandboxing))

- Linux で動くが、既定では切ってある。Bash などのコマンドだけを囲み、Read、Edit、Write の道具は囲まない
- 「Bash のサンドボックスはセキュリティの境界ではない」と書かれ、コンテナや仮想マシンの中で動かすことを勧めている。CI や GitHub が用意するランナーで動くかは、書かれていない

**認証の情報** ([環境変数の文書](https://code.claude.com/docs/en/env-vars)、Action の [docs/security.md](https://github.com/anthropics/claude-code-action/blob/bbf0250c9672175517039bce8e01e0ec1dfc7b23/docs/security.md))

- `CLAUDE_CODE_SUBPROCESS_ENV_SCRUB=1` で、Claude Code が起こすプロセス (Bash のコマンド、hook、stdio の MCP サーバー) の環境から、認証の情報を消す。変数の名前か値で見分ける。GitHub のトークンとプロキシの設定は残す
- Action の文書は、この消去を「Anthropic、クラウド、GitHub Actions のシークレットの、できる範囲での消去」と書き、Linux で bubblewrap があれば、プロセスを PID の名前空間でも分けるとしている。「プロンプトインジェクションの危険を減らすが、なくしはしない」
- ただし Action は、bubblewrap (と socat) を、`allowed_non_write_users` を設定したときだけ入れる (action.yml の「Install subprocess isolation dependencies」の step)。この入力を使わない工場では、自分で入れないと、プロセスは PID の名前空間で分かれない。分かれないと、同じユーザーで動くプロセスから、Claude のプロセスの環境 (`/proc/<pid>/environ`) を読める見込みがある
- Action が GitHub App で受け取るトークンは、短い期間だけ効き、そのリポジトリだけに使える
- Action は、起動した人がリポジトリの書き込み権限を持つかを確かめる。GitHub App とボットからは、`allowed_bots` を設定しない限り起動しない
- 実行が取り消されたり時間切れになったりしたときは、Action が Claude と、それが起こしたプロセスを止め、App のトークンを取り消す
- Action の既定は auto モード (安全の審査が、許可のルールにない呼び出しを決める) で、文書は「審査であって境界ではない。Claude が動かせるものを厳密な一覧にするなら、`--permission-mode acceptEdits` か `default` を使う」と書いている

**Action の許可リスト** ([リポジトリの Actions の設定の文書](https://docs.github.com/en/repositories/managing-your-repositorys-settings-and-features/enabling-features-for-your-repository/managing-github-actions-settings-for-a-repository)、[REST API](https://docs.github.com/en/rest/actions/permissions))

- リポジトリの設定で、使ってよい Action を、パターン (`OWNER/REPOSITORY@TAG-OR-SHA`、ワイルドカード) の一覧に限れる。`!` で止めることもできる。ローカルの Action (`./`) は使える
- 「Require actions to be pinned to a full-length commit SHA」(API では `sha_pinning_required`) を有効にすると、コミットの SHA で固定していない Action を使うワークフローは失敗する
- BrainCase の今の設定は、すべての Action を許し (`allowed_actions: all`)、SHA の固定を必須にしていない (2026-12-29 に API で確かめた)

## 照らした基準

| 基準 | 当たるか、どう判断したか |
|---|---|
| constraints (越えてはいけない線) | A-5: 3つの段を置く (「決定」の表)。実行時の強制 (managed settings) は、うっかりや素朴な指示から守る補助で、境界ではない。境界は、ランナーの仮想マシン、トークンの権限と期間、ruleset と人の承認に置く (「決定」の「何を境界とするか」)。A-2: 許可リストの実体をワークフローの中に置き、変えるときは人がレビューする。エージェントはワークフローを変えられない (専用の GitHub App にワークフローの書き込みを持たせない)。A-4: 認証の情報を、エージェントが起こすプロセスの環境から消す。消せない GitHub のトークンは、短い期間だけ効き、権限を絞ったものにする。A-8: 外部の入力を通じて道具を使わせようとする指示が、許可リストの外の道具を素直に動かすことはない。コードを書いて動かす形で回り込まれたときは、境界の側で害を限る |
| クオリティ (品質基準) | 許可リストを変える PR も、ほかの PR と同じ品質ゲートと人の承認を通す |
| non-goals (扱わない領域、部品に任せるもの) | 道具の安全の検査ツールと実行時の制御は、部品に任せる (non-goals の部品に任せるもの)。実行時の強制は Claude Code の managed settings、Action の許可リストは GitHub の設定に任せ、自前で作らない |
| バリュー (1位から順に) | 1位「小さく試して測る」: L1 では、外から入れる道具 (スキル、プラグイン、MCP サーバー) を許可リストに入れずに始める。そのため、導入前の検査の道具は、最初の道具を足すときに入れる。3位「迷ったら人に回す」: 許可リストに足すのは、人が承認する PR だけにする。4位「判断の理由を残す」: 許可リストの変更は、PR とマージの記録に残る。5位「既存のものを組み合わせる」: managed settings、GitHub の Actions の設定、Action の消去の仕組みを組み合わせる |
| positioning (同質化と差別化) | F12 (道具の安全): 「AI が検査 → 人が承認 → 許可リスト」を、PR のマージとして記録に残る流れにする。この ADR は、その最初の形になる |

## 選択肢

実行時の強制 (許可リストの実体をどこに置き、何で効かせるか):

| 選択肢 | 良い点 | 悪い点 |
|---|---|---|
| ワークフローの中に managed settings を書き、Claude を動かす前の step で `/etc/claude-code/managed-settings.json` に置く | ユーザーやプロジェクトの設定 (リポジトリの `.claude/`) と `--allowedTools` で上書きできない。値がワークフローの中にあるので、エージェントがワークフローの PR で変えることはできず、変えるときは人がレビューする | 同じジョブの中で root の権限を持つコマンドは、ファイルを書き換えられる。エージェントは、許されたコマンド (`make` など) を通じて自分の書いたコードを動かせ、ランナーでは `sudo` と Docker が使えるので、境界にはならない |
| Action の `claude_args` の `--allowedTools` だけで絞る (実行基盤の ADR の仮の許可リスト) | 一番軽い | リポジトリの `.claude/settings.json` など、ほかの段の許可のルールと合わさる。MCP サーバー、プラグイン、hook、スキルを止める設定がない |
| 許可リストをリポジトリのファイル (例: `.claude/settings.json`) に置く | 1か所にまとまる | エージェントが PR で変えられ、A-2 の人のレビューが効かない。ユーザーや `--allowedTools` で足せる |
| MCP の経路を分けて囲む部品 (ToolHive、Docker MCP Gateway) | MCP サーバーの通信先の制限や、秘密の情報の遮断ができる | L1 では MCP サーバーを足さないので、今は要らない |

許可のモード:

| 選択肢 | 良い点 | 悪い点 |
|---|---|---|
| `acceptEdits` と、許可のルールの一覧 (一覧にないコマンドは止める) | 動かせるものが一覧どおりになり、A-5 の「許可リストにないものは使わない」に合う | 一覧にないコマンドが要る作業は止まる。一覧を育てる手間がかかる |
| auto モード (Action の既定) | 止まりにくく、一覧の手間が少ない | 一覧にない呼び出しを、安全の審査が通すことがある。Action の文書が「境界ではない」と書いている |

Action の許可リスト:

| 選択肢 | 良い点 | 悪い点 |
|---|---|---|
| リポジトリの設定で、使ってよい Action を `OWNER/REPOSITORY@*` のパターンに限り、SHA の固定を必須にする | GitHub が実行の前に止める。SHA を上げる (Dependabot の PR) たびに設定を変えなくてよい。版のすり替えは SHA の固定で防ぐ | 設定はリポジトリのファイルではないので、ファイルに書いて人が gh で入れる (ruleset と同じ) |
| パターンに SHA まで書く | 版まで設定で縛れる | Dependabot が SHA を上げるたびに、設定も変える必要がある。SHA の固定の必須と、ワークフローの PR のレビューで足りる |
| 設定は変えず、ワークフローの PR のレビューだけで見る | 手間がない | 見落としを止める仕組みがない |

認証の情報を切り離す方法:

| 選択肢 | 良い点 | 悪い点 |
|---|---|---|
| `CLAUDE_CODE_SUBPROCESS_ENV_SCRUB=1` で、エージェントが起こすプロセスの環境から消す。GitHub のトークンは、短い期間だけ効き、権限を絞った App のものにする | 設定1つで効く。Bash のコマンドから、AI への認証の情報 (サブスクリプションのトークン、AWS の一時的な鍵) を読めなくする | できる範囲での消去で、すべての形を消すとは限らない。GitHub のトークンは残る (エージェントが push や PR に使う) |
| Bash のサンドボックスを有効にする | ファイルの書き込みと通信先を絞れる | 公式の文書が境界ではないとしている。CI で動くか書かれていない。Read などの道具は囲まない |
| 認証の情報を別のプロセス (プロキシ) に持たせ、エージェントのプロセスには渡さない | エージェントから技術的に読めなくなる | Claude Code の公式の Action には、その仕組みがない。自前で作ることになり、部品で足りるうちは non-goals の条件に当たらない |
| ランナーの通信先を許可リストに限る部品 (例: 通信を見張る Action) | 持ち出しの道を細くできる | Action をもう1つ許可リストに足す。L1 では、扱うのが公開のリポジトリで、持ち出されて困る秘密の情報はシークレットだけである |

## 決定

L1 の工場では、A-5 の3つの段を次の部品で置く。

| 段 | 部品 | L1 の中身 |
|---|---|---|
| 導入前の検査 | 許可リストを変える PR の、AI のレビュー (Step 3 のレビュー用のエージェント) と人の承認 | L1 では、外から入れる道具 (スキル、プラグイン、MCP サーバー) を許可リストに入れない。最初に足すときに、検査の道具 (候補は Cisco の skill-scanner と mcp-scanner) を選んで、その PR の必須のチェックにする |
| 実行時の強制 | Claude Code の managed settings (補助) | ワークフローの中に書き、Claude を動かす前の step で `/etc/claude-code/managed-settings.json` に置く。うっかりや素朴な指示で、許可リストの外の道具を使うことを止める。境界ではない |
| 更新やすり替えの検出 | コミットの SHA での固定と、Action の許可リスト | 使う Action はすべて SHA で固定し、リポジトリの設定で SHA の固定を必須にする。Claude Code の版は、Action のロックファイルで決まるので、Action の SHA の固定で一緒に決まる。Claude Code と、そのプラグインの自動の更新を止める |

### 何を境界とするか

エージェントには、実装とテストのために、コードを動かすコマンドを許す。エージェントは自分の書いたコードを動かせ、ランナーでは `sudo` と Docker が使えるので、Claude Code の設定 (managed settings、許可のルール) は、エージェントが本気で回り込むことを止める境界にならない。`.claude/settings.json` の禁止 (CLAUDE.md) と同じく、補助として扱う。

境界は、次に置く。

- **ランナーの仮想マシン**: ジョブごとに作り直され、ジョブが終われば消える
- **トークンの権限と期間**: GitHub App のトークンは、そのリポジトリだけに、短い期間だけ効き、ワークフローの書き込みを持たない。AI への認証の情報は、エージェントが起こすプロセスから読めないようにする (「認証の情報の切り離し」)
- **ruleset と人の承認**: エージェントが何をしても、develop と main には、必須のチェックと人の承認を通らなければ入らない

あわせて、回り込みの道を細くするため、ワークフローを作るときに次を試し、できるものは入れる。

- managed settings を置いた後に、ランナーのユーザーから `sudo` を外す
- エージェントのジョブでは Docker を使わない (手元の `make` ではなく、CI と同じく setup-beam で mix を直接動かす)。Docker のグループから外せるかも試す

### 実行時の強制: managed settings の中身

- **許可のルール**: `allowManagedPermissionRulesOnly` を有効にし、managed settings の許可のルールだけを効かせる。許可のモードは `acceptEdits` にし、許可のルールにないコマンドは止める (auto モードにしない)。許可のルールの最初の一覧は、工場のワークフローを作るときに、実装に要る最小のもの (`make` の品質ゲート、`git` の決まった操作、`gh` の読むだけの操作など) から決める
- **許可しないもの**: `sudo`、パッケージの導入、managed settings のファイルとワークフローのファイルへの書き込み、任意の通信 (`curl` など) は許可しない。`.claude/settings.json` の禁止 (マージと承認) と同じものも、managed settings で禁止する
- **MCP サーバー**: `allowManagedMcpServersOnly` を有効にし、`allowedMcpServers` には、Action が自分で用意するサーバーだけを入れる。名前での照合は境界ではないので、ほかの経路 (`.mcp.json`、`--mcp-config` の追加) からサーバーを足せないことを、ワークフローを作るときに確かめる
- **プラグイン、スキル、hook**: `strictKnownMarketplaces: []`、`disableSideloadFlags`、`allowManagedHooksOnly`、`strictPluginOnlyCustomization` で、managed settings にないものを止める
- **自動の更新**: 環境変数 `DISABLE_AUTOUPDATER=1` を設定する

### Action の許可リスト

- リポジトリの設定で、使ってよい Action を、今使っている Action の `OWNER/REPOSITORY@*` のパターンだけに限る。GitHub の作った Action と、Marketplace の認証済みの作者の Action を、まとめて許すことはしない
- SHA の固定を必須にする (`sha_pinning_required: true`)
- 設定は、ruleset と同じく、ファイルに書いて人が gh (REST API) か画面で入れる。エージェントは入れない
- 新しい Action を使うときは、ワークフローを変える PR に、設定のファイルの変更も含め、AI のレビューと人の承認を通す (A-2、A-5)

### 認証の情報の切り離し

- 工場のジョブで、`CLAUDE_CODE_SUBPROCESS_ENV_SCRUB=1` を設定する。エージェントが起こすプロセスの環境から、AI への認証の情報 (サブスクリプションのトークン、Bedrock の一時的な鍵) を消す
- Claude を動かす前の step で、bubblewrap と socat を入れ、Ubuntu の AppArmor の制限 (`kernel.apparmor_restrict_unprivileged_userns`) を外す (Action が `allowed_non_write_users` のときに行う step と同じ)。エージェントが起こすプロセスを PID の名前空間で分け、Claude のプロセスの環境を読めないようにする
- GitHub のトークンは、エージェントが push や PR に使うので消せない。代わりに、工場の専用の GitHub App の、短い期間だけ効くトークンにし、権限を contents、pull requests、issues の書き込みに絞る (実行基盤の ADR)。このトークンで develop と main に直接入れることは、ruleset が止める。マージには人の承認が要る
- App のトークンで付けたラベルや作った Issue は、ワークフローを起動できる。Action は、書き込み権限を持たない人と、App やボットからは起動しない (`allowed_bots` を設定しない限り)。工場では `allowed_bots` と `allowed_non_write_users` を設定せず、この既定に頼る。二重の守りとして、ワークフローでも、`factory:ready` を付けたのが人 (App やボットではないアカウント) であることを確かめる
- Bash のサンドボックスと、ランナーの通信先の制限は、L1 では使わない。ランナーはジョブごとに作り直される仮想マシンで、それを境界とする

理由:

- managed settings は、ほかのどの段でも上書きできない、Claude Code の公式の強制の仕組みである。値をワークフローに置けば、許可リストを変えるときは人のレビューを通る (A-2、A-5)。ただし、コードを動かすエージェントには境界にならないので、境界はランナー、トークン、ruleset と人の承認に置く
- auto モードは便利だが、公式の文書が境界ではないとしている。A-5 の「許可リストにないものは使わない」に合うのは、一覧どおりにしか動かない形である
- 外から入れる道具を L1 で許可リストに入れなければ、導入前の検査の道具は、まだ要らない。要るときに、そのときの候補を比べて選ぶ (バリュー1位)
- Action のすり替えは、SHA の固定で防げる。必須にすれば、固定を忘れた変更も GitHub が止める
- 認証の情報を技術的に切り離す完全な仕組みは、部品にない。消去と、トークンの権限と期間を絞ることで、漏れたときの害を小さくする

## 結果

- 工場のワークフローを作るとき (Issue #2 の Step 3) に、managed settings と `CLAUDE_CODE_SUBPROCESS_ENV_SCRUB` を入れる。入れていないワークフローは動かさない。実行基盤の ADR の「仮の許可リスト」は、この ADR の managed settings で置き換える
- ワークフローを作るときに、次を試してから動かす
  - リポジトリの `.claude/settings.json` や `--allowedTools` で許可のルールを足しても効かないこと
  - 許可のルールにないコマンド (例: `curl`) が止まること
  - Bash のコマンドの環境から、AI への認証の情報が消えていること (サブスクリプションのトークンと、Bedrock の一時的な鍵の両方)
  - Action が用意する MCP サーバーが動き、ほかの経路でサーバーを足せないこと
  - bubblewrap を入れたとき、Bash のコマンドから Claude のプロセスの環境 (`/proc/<pid>/environ`) を読めないこと
  - `sudo` を外したとき、エージェントの作業 (品質ゲート、git、gh) が動き、`/etc/claude-code/managed-settings.json` を書き換えられないこと
  - Docker を使わずに品質ゲートを動かせること
- 人が、リポジトリの Actions の設定 (使ってよい Action のパターンと、SHA の固定の必須) を入れる。設定のファイルの置き場所は、ruleset とそろえる (Issue #32 で決めるリポジトリの設定と合わせる)
- 許可のルールの一覧は、最初は小さく、工場の実行の記録 (止められたコマンド) を見て、ワークフローの PR で足していく
- エージェントは GitHub のトークンを読める。漏れたときにできることは、そのリポジトリでの contents、pull requests、issues の書き込みに限られ、ruleset と人の承認で develop と main には入らない
- `Edit` の許可のルールは、`allowManagedPermissionRulesOnly` を有効にしても、ほかの段 (リポジトリの `.claude/settings.json` など) から足せる。`acceptEdits` では、もともと作業の場所の中を編集できるので、増えるのは作業の場所の外の編集である。`sudo` を外せば、ランナーのユーザーが書けない root のファイル (managed settings を含む) は守られる
- `sudo` と Docker を外せなかったときは、managed settings はエージェントが書き換えられるものとして扱い、境界 (ランナー、トークン、ruleset と人の承認) だけに頼る
- 手元 (L0) で人が使う Claude Code には、この仕組みを課さない
- 2026-12-29 の追記 (工場の最初の試し、#39): managed settings の中身を2つ変えた (#41)
  - `disableSideloadFlags` は入れない。Action は自分の MCP サーバーを `--mcp-config` で渡すため、入れると Claude Code が「`--mcp-config` は managed settings で止められている」で起動しなかった。MCP サーバーは、`allowManagedMcpServersOnly` と `allowedMcpServers` で限る。これで、プラグインやエージェントを起動の引数 (`--plugin-dir`、`--agents`) で足す経路は止まらなくなる。ただ、Claude Code を起動する引数はワークフロー (人がレビューする) が決め、エージェントは自分の起動の引数を変えられない。`strictKnownMarketplaces: []` と `strictPluginOnlyCustomization` は残す
  - `CLAUDE_CODE_SUBPROCESS_ENV_SCRUB=1` のとき、Claude Code は許可のモードを `default` に戻す (警告: 「Permission mode forced to default」)。`acceptEdits` で作業の場所の中を編集できる、という前提が外れたので、作業の場所の中の編集を managed settings の `Edit` のルールで許し、`.github` と `.claude` の下は禁止のルールで止める (`.claude/settings.json` を書き換えさせると、`Edit` の許可のルールを足して、作業の場所の外 (Action の git のラッパーなど) の編集を許せてしまう)
- 2026-12-29 の追記 (AI のレビューのジョブ): 工場に、実装の後に PR をレビューするジョブを足した。守り (プロセスの分離、managed settings、sudo と Docker を外す) は、実装とレビューで共通にするため、`.github/actions/factory-guard` に移した。決定の中身は変えない
  - 禁止のルールは共通にし、許可のルールはジョブごとに渡す。レビューのエージェントには、読む道具と `gh pr view`、`gh pr diff`、`gh pr comment`、`gh issue view`、`git diff`、`git log`、`git show` だけを許し、編集 (`Edit`、`Write`、`NotebookEdit`) とコードの実行 (mix など) は禁止する
  - レビューのジョブは、作業の場所を develop のままにし、PR のブランチは取ってくるだけにする (取り出さない)。PR のブランチはエージェントが書いたもので、取り出すと、守りの Action や指示のファイルをすり替えられるうえ、Claude Code が PR のブランチの CLAUDE.md を指示として読み込むため
- 2026-12-29 の追記 (修正のジョブ): 人が工場の PR に `@braincase-factory` で始まるコメントを書いたら、修正のエージェントが直して同じブランチに push する (`factory-fix.yml`)。決定の中身は変えない
  - 起動するのは、リポジトリに書き込める人 (持ち主、組織の人、共同作業者) のコメントだけで、App やボットのコメントでは動かない (Action も書き込み権限を確かめる)。工場が作った PR でだけ動く
  - 修正のエージェントの道具は、実装と同じ (守りの Action の `writer`)。許可のルールは、守りの Action の中に役目 (`writer`、`reviewer`) ごとに置き、ワークフローは役目の名前だけを渡す (同じ一覧を写さないため)
  - PR のブランチは Action が取り出す。そのとき Action は、CLAUDE.md、`.claude/`、`.mcp.json` などを、マージ先のブランチ (develop) のものに戻す (固定した SHA のソースで確かめた)。`docs/policy/` は戻らないので、`docs/policy/` を変えている PR では修正を動かさない (policy は人だけが変える)
- 2026-12-30 の追記 (3回目の試し、#56): 作業の場所の中の編集を許すルール `Edit(./**)` と、`.github` と `.claude` の下の禁止のルールは、「今いるディレクトリ」からの場所だった ([許可のルールの文書](https://code.claude.com/docs/en/permissions)。`//path` が絶対の場所)。実装のエージェントが `cd app` をした後は `app/` の下だけを指し、リポジトリの直下の `Makefile` と CLAUDE.md の編集が止められた。許可を作業の場所の絶対の場所 (`//<作業の場所>/**`) で書き、禁止は相対と絶対の両方で書くようにした (禁止は許可より先に照らされ、許可で例外は作れない)。あわせて、作業の場所の `.git` の下の編集も禁止に足した (フックを書くと Action の git のラッパーが動かし、config を書くと push の先を変えられるため。コミットと push はラッパーが行うので、直接編集する用はない)。あわせて、実装と修正のエージェントに `mix brain_case.*` (BrainCase の mix のタスク) を許した (人が決めた。作ったタスクを自分で動かして確かめるため。`mix test` で自分のコードはもう動かせるので、守りの面はほとんど変わらない)。決定の中身は変えない
- 2026-12-30 の追記 (#58): 修正のジョブで、PR の本文を直させられるようにした。エージェントには `gh pr edit` を許さない (本文のほかにマージ先やラベルなども変えられ、許可のルールはコマンドの頭の文字列で照らすので、本文だけに絞れない)。エージェントは新しい本文を作業の場所の `.factory/pr-body.md` に書き (`.git/info/exclude` でコミットに入れない)、エージェントの後の step がデータとして読んで確かめてから、`gh pr edit --body-file` で本文だけを書き換える。確かめるのは、ふつうのファイルでリンク (シンボリックリンクとハードリンク) ではないこと (作業の場所の外のファイルを本文に載せさせないため)、空でなく上限を超えないこと、PR とつないだ Issue の `Closes` が残っていること。決定の中身は変えない
- 2026-12-30 の追記 (4回目の試し、#61): 上の `.git` の下の禁止で、工場がコミットできなくなった。Claude Code は `Edit` の禁止のルールを、プロセスの分離 (bubblewrap) の書き込みの禁止にも写すので、分離の中で動く Action の git のラッパーも `.git` に書けなくなった (`.git/index.lock` を作れなかった)。PR のレビューで「git のコマンドはこの禁止に当たらない」と見たのは誤りだった。禁止を、git がコミットと push のときに書かない `.git/hooks` と `.git/info` の下だけに絞った (フックを書くとラッパーが動かす。`info/exclude` は工場がコミットに入れないファイルを決める)。`.git/config` は git が書くことがあるので禁止しない (push の先を変えられても、トークンはこのリポジトリだけのもので、ruleset と人の承認が develop と main を守る)。なお、エージェントが分離の中で失敗したコマンドを、分離の外で試し直していた (`dangerouslyDisableSandbox`)。試し直しを閉じると、通信するコマンド (`git push`、`gh` など) が動かなくなるおそれがあるので、ここでは閉じず、別の Issue (#63) で扱う。決定の中身は変えない
- 2026-12-30 の追記 (#63、プロセスの分離が何を制限するか): 上の #61 の追記で「エージェントが分離の外で試し直していた」と書いたが、試し直しは分離の外へ出ていなかった見込みが高い。次のことが分かった
  - 工場では、Claude Code の Bash のサンドボックス (`sandbox.enabled`) は入っていない。[サンドボックスの文書](https://code.claude.com/docs/en/sandboxing) は「有効にするまで切れている」とし、工場の managed settings も Action も有効にしていない。上の「決定」のとおり (L1 では Bash のサンドボックスと通信先の制限を使わない)。そのため、エージェントのコマンドは外と通信できる (`git push`、`gh` が通る)。これは決定のとおりの動きである
  - 工場の分離は、`CLAUDE_CODE_SUBPROCESS_ENV_SCRUB=1` と bubblewrap による。[環境変数の文書](https://code.claude.com/docs/en/env-vars) が書く役目は、Claude Code が起こすプロセスの環境から認証の情報を消すことで、Action の [docs/security.md](https://github.com/anthropics/claude-code-action/blob/bbf0250c9672175517039bce8e01e0ec1dfc7b23/docs/security.md) は、Linux で bubblewrap があれば、PID の名前空間でも分けると書いている。どちらも、この設定がサンドボックスを有効にするとは書いていない。`Edit` の禁止が書き込みの禁止にも効くこと (#61 の `.git/index.lock`) は、文書には書かれておらず、動きで見えたものである
  - `dangerouslyDisableSandbox` は、名前から、Claude Code のサンドボックスを外して試し直すための印と見られる (調べた文書には、この名前の説明がない。文書が書くのは「サンドボックスの外での試し直しを頼める」ことと、それを `sandbox.allowUnsandboxedCommands` で止められることまで)。#61 では、エージェントがこの印で git のラッパーを試し直したが、同じ Read-only file system のエラーになった (エージェントの報告。その実行の記録は残っていない)。1回の観察では、この印で `.git` の下の書き込みの禁止は外れなかった
  - #63 で、実行のまとめに、この印が付いたコマンドの一覧を足した (PR #70。見出しは「サンドボックスを外す印を付けたコマンド」。印を付けても工場の分離の外へ出るとは限らないため)。#71 の実行 (実装、レビュー、修正、修正の後のレビュー) では、どれも「なし」だった。一覧は残し、これからも見張る
  - 通信してよいホストの一覧 (`sandbox.network.allowedDomains`) と、サンドボックスの外での試し直しを禁じる設定 (`sandbox.allowUnsandboxedCommands`) は、サンドボックスの設定なので、サンドボックスが切れている今は効かない。入れるなら、上の決定を変えることになる。2026-12-30 に人が、決定は変えないと決めた。決定の中身は変えない
  - 試し直しで書き込みの禁止を抜けられないことは、`.github` などの下の編集が止まることと一緒に、わざと試して確かめる (#2 の Step 3 の残り)
- 2026-12-30 の追記 (#54): 工場の PR は、Issue を閉じる言葉 (`Closes #番号` など) を使わなくした。マージの後に、ワークフロー (`factory-merged.yml`。エージェントではない) が、PR の本文で満たしたとした項目に当たる Issue のチェックボックスを埋めてから、Issue を閉じるため (人の承認とマージを、確かめた印とみなす。決まりは templates/issue/README.md)。そのため、上の #58 の追記の確かめのうち「`Closes` が残っていること」は、「Issue を閉じる言葉がないこと」に変えた。PR とつないだ Issue は、本文ではなく、工場のワークフローが Issue から作るブランチの名前 (`claude/issue-<番号>-...`) から読む。エージェントに Issue の本文を書き換えさせないことは変えない。ワークフローが Issue の本文に足すのは、チェックボックスの印と決まった言葉だけで、エージェントが書いた文は写さない
- 2027-01-01 の追記 (#153、キャッシュの認証の情報): エージェントが後の step からキャッシュの認証の情報を取り、develop のキャッシュを汚せないかを調べた。取れるものとして扱うが、汚せない。決定の中身は変えない
  - キャッシュと artifact の認証の情報 (`ACTIONS_RUNTIME_TOKEN`) は、JavaScript の Action (後片付けの step と、composite の中の JavaScript の step を含む) とコンテナの Action にだけ渡り、`run` の step には渡らない ([runner](https://github.com/actions/runner) v2.339.1 の `NodeScriptActionHandler.cs`、`ContainerActionHandler.cs`、`ScriptHandler.cs`)。同じトークンは、ジョブに `id-token: write` の権限があるときだけ、`ACTIONS_ID_TOKEN_REQUEST_TOKEN` として `run` の step にも渡る。工場のジョブには、この権限を付けない
  - エージェントは、後の step が動かすものを変えられる。Action は、セッションの後に `GITHUB_ENV`、`GITHUB_PATH`、git の設定を元に戻し、runner は `GITHUB_ENV` での `NODE_OPTIONS` を拒む。しかし、Action の [docs/security.md](https://github.com/anthropics/claude-code-action/blob/bbf0250c9672175517039bce8e01e0ec1dfc7b23/docs/security.md) の「What a session can leave behind」が書くとおり、許したコマンド (工場では `mix test` など) で動くコードは、後の step が動かすファイル (ほかの Action のコードを含む) を書き換えられる。プロセスの分離 (認証の情報の消去と PID の名前空間) は、ファイルの書き込みを止めない。そのため、後の JavaScript の step (artifact を上げる step、`actions/checkout` の後片付けなど) を通して、このトークンを取れるものとして扱う
  - それでも、develop のキャッシュは汚せない。GitHub は、既定のブランチの範囲のキャッシュに書ける起きかたを `push`、`workflow_dispatch`、`schedule` などに限り、ほかの起きかた (工場の `issues` と `issue_comment`、記録の `workflow_run`) で既定のブランチに解決される実行には、読むだけを許す。この制限は、ジョブのキャッシュのトークンの範囲で効かせる ([キャッシュの文書](https://docs.github.com/en/actions/reference/workflows-and-actions/dependency-caching)、[ワークフローの書き方の文書の `cache-mode`](https://docs.github.com/en/actions/reference/workflows-and-actions/workflow-syntax#cache-mode))。2027-01-01 の実行のログの「Set up job」でも、工場の実装とレビューのジョブと記録のジョブは `Cache mode: read` で、develop への push と PR の CI は `write` だった。ほかに、既にある鍵のキャッシュは上書きできない
  - ワークフローに `cache-mode: write` か `write-only` を明示すると、低い信頼の起きかたでもこの制限を外せる (ワークフローの書き方の文書)。そのため、工場のワークフロー (`factory.yml`、`factory-fix.yml`。呼び出すレビューのワークフローにも効く) と記録のワークフロー (`factory-record.yml`) の先頭に `cache-mode: read` を明示した (人が決めた)。起きかたを後から変えても、書けるようにならない
  - 試しのジョブは作らず、文書と実行のログで確かめた (人が決めた。`issues` などの起きかたのワークフローは develop にないと動かないので、試すには試しのワークフローを develop に入れる必要がある)
  - 取れたトークンで、同じ実行の artifact を上げ直すことはできる。記録の偽物は、記録のワークフローが artifact ができた時刻で見分ける (#144)
- 2027-01-02 の追記 (#176、利用状況の取り込み): 利用状況の取り込みのワークフロー (`activity-record.yml`) にも、上の 2027-01-01 の追記と同じく `cache-mode: read` を明示した。`schedule` と `workflow_dispatch` で動くので、明示しないと develop のキャッシュに書ける。エージェントは動かないが、キャッシュの保存は `elixir.yml` の develop のジョブに任せるため

## 見直す条件

- 外から入れる道具 (スキル、プラグイン、MCP サーバー) を、初めて許可リストに足すとき (導入前の検査の道具を選ぶ)
- Bash のサンドボックスが CI で境界として使えると、公式の文書で分かったとき
- 認証の情報を、エージェントのプロセスから技術的に切り離す仕組みが、部品で使えるようになったとき
- 機密度の高いコードを扱うとき (通信先の制限や、CodeBuild のランナーへの移行を考える)
- L2 に上がる前 (長いループや並列での実行で、許可リストの育て方が変わる)
- Action か Claude Code が、managed settings、消去の仕組み、許可のモードを変えたとき
- GitHub がキャッシュの `cache-mode` の扱い (低い信頼の起きかたを読むだけにすること) を変えたとき。工場のジョブに `id-token: write` を足すとき
