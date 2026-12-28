# positioning.md のための調査メモ

[positioning.md](../positioning.md) を作るために、エージェントに下調べさせた結果 (2026-12-27 時点)。事実には出典と確度 (確認済み / 推測) を添える。製品の状態は変わりやすいので、判断に使う前に出典を確かめ直す。

## 調査1: 競合と部品の候補

区分: 競合 = BrainCase と同じ役割を狙うもの、部品 = BrainCase が組み込めるもの。両方に当てはまるものもある。

### 束ねる仕組み・工場 (BrainCase に一番近い層)

| 名前 | 何か | タスクを作るのは | 人の関わり方 | 扱う工程 | 区分 | 確度 |
|---|---|---|---|---|---|---|
| Symphony (OpenAI) | Linear のボードを制御面にし、issue ごとに Codex のエージェントを動かす仕様と参照実装 (2026-04 公開) | 人が起票。エージェントも範囲外の改善や子タスクを起票する | 引き渡しの状態 (Human Review など) で止まる。入力を求めた実行は失敗扱い。リスクでの振り分けはない | 実装、レビュー | 競合・部品 (設計を参考にする) | 確認済み |
| Fabro | 熟練エンジニア向けの OSS の "dark software factory"。工程をグラフで定義し、人の承認ゲートを挟める。全イベントを記録して検索できる | 人がワークフローと目標を定義 | 承認ゲート | 計画、実装、検証 | 競合 (呼び名が同じ)・部品 (実行エンジン) | 確認済み |
| multica | 人とエージェントが同じカンバンに並ぶ作業場。多数の CLI エージェントを動かせる | 人がエージェントに割り当てる。定期実行で issue を作る機能もある | 判断が必要なときだけ通知。差分はレビューを通す | 実装、レビュー | 競合 (カンバンとエージェントを同僚として扱う体験が重なる) | 確認済み |
| StrongDM の Software Factory | 仕様とシナリオからエージェントが実装し、人はコードを書かず読まない実践の記録。評価用のシナリオをエージェントから隠す | 人が仕様を書く | AI による評価 | 実装、検証 | 部品 (方法論) | 確認済み (事業の継続は不明) |
| Red Hat の Agentic Software Factory | 企業向けの参照設計。要件やエラーログから issue を起票し、実装と PR レビューまで行う | エージェント | 記述なし | 要件、実装、レビュー | 競合 (企業向け) | 推測 |
| AWS AI-DLC | AI 駆動開発のワークフローとルールの OSS。複数のエージェント向けに生成する | 人 | 承認ゲート (サンプル) | 要件〜実装 | 部品 | 確認済み (細部は推測) |
| GitHub Agentic Workflows | Markdown のワークフローを Actions に変換する。権限は既定で読み取りだけで、書き込みは issue・コメント・PR の作成に限る | 人が定義 | — | 自動化の実行基盤 | 部品 (実行基盤とガードレール) | 確認済み |
| Paperclip | エージェントで構成した「会社」を動かす OSS。目標、予算、定期実行を持つ | 目標から | 重要な局面で人が承認 | 開発に特化していない | 周辺の競合 | 推測 |

### 作業者としてのコーディングエージェント (すべて部品)

- 共通の型: issue やラベル、コメントで起動し、サンドボックスで実装とテストをして PR を出す。レビューとマージは人が行う
- 例: Devin、GitHub Copilot coding agent、Kiro (要件と受け入れ条件を作り、曖昧さや矛盾を指摘する)、Cursor のイベント起動、Claude Code の GitHub Actions、OpenHands、Factory.ai (受け入れ条件を人と合意してから着手する)
- Google Jules は現状を確認できなかった

### 仕様駆動・計画

- GitHub Spec Kit: 仕様 → 計画 → タスク → 実装の流れ。多数のエージェントに対応 (部品、確認済み)
- Linear のエージェント: issue の作成やトリアージの提案、外部のエージェントへの割り当て (競合・部品、推測)

### 測定と学び

- PostHog Self-driving: エラー、セッションのリプレイ、問い合わせなどを監視し、エージェントが調査して PR を出す。プロダクトの判断が要るものは人に回す。変更が指標を動かしたかを確かめて次に生かす。仮説や A/B テストを自動で設計するかは記載なし (一番有力な部品で、一部は競合。確認済み)
- LaunchDarkly、Statsig: AI は人が書いた仮説を整える程度で、自分では仮説を作らない (部品)

### 業界でそろっているもの

1. issue やラベル、コメントを起点にエージェントを起動する (GitHub、Linear との連携)
2. 隔離した環境で実装とテストをし、PR を出す
3. 人のレビューと承認ゲート (自動マージはしない)
4. 複数の CLI エージェントやモデルを差し替えられる
5. カンバンでの見える化、止まったエージェントのやり直し
6. 実行の記録、コスト、監査
7. チャットからの起動や指示
8. 仕様駆動の計画 (要件 → 設計 → タスク)
9. エラーの検知を起点にした起動

### 想定している差別化の検証

| 想定 | 既存の製品の状況 | 差別化の強さ |
|---|---|---|
| AI がタスクを作り、管理する | Symphony、Red Hat、multica が部分的に起票する。人が優先順位だけを決め、タスク化はすべて AI、まで徹底したものはない | 弱い (徹底度だけが差) |
| 課題そのものを問い直す | Kiro や Factory.ai は曖昧さの指摘や受け入れ条件の合意まで。作るべきかを疑い、データや A/B テストで確かめてから作るものはない | 中 (有望) |
| リスクに応じて任せる | 一律に PR レビューか、入力を求めたら失敗、が主流。PostHog と multica に萌芽がある | 中〜強 |
| エンジニアでない人も使える | Symphony や Linear は企画やデザインの起票を想定。ただし成果物の判断は PR レビューで、エンジニア向け | 中 |
| 本番のデータでサイクルを閉じる | PostHog Self-driving がバグや使いにくさの修正では実現している。新しいプロダクトの仮説、機能、実験を回すものはない | 強い。ただし PostHog が近づいている |

### 誰も十分に扱っていないもの

- 調査 → 仮説 → 実験の設計 → A/B テスト → 判定 → 次の課題、というプロダクトの側のサイクル (コードの側のサイクルは成熟してきた)
- 入力を課題の優先順位だけにし、ほかはすべて AI が分解し管理する進め方
- リスクの階層に応じて任せる範囲を変え、人に回す方針 (constraints と品質基準を機械が読める形で持つ)
- 新しいプロダクトを立ち上げる2〜3人のチーム向けの、軽く自前で運用できるもの (既存の多くは大企業向けか熟練エンジニア向け)

### 一番近い競合

- 体験と対象: multica (OSS、カンバン、人とエージェントが混ざる)
- 思想: Symphony (ボードを制御面にし、エージェントも起票する)
- 呼び名: Fabro ("dark software factory" を名乗る。ただし熟練エンジニア向けの実行エンジン)
- サイクルを閉じる部分: PostHog Self-driving

### 出典

- <https://openai.com/index/open-source-codex-orchestration-symphony/>
- <https://github.com/fabro-sh/fabro> / <https://docs.fabro.sh/getting-started/why-fabro>
- <https://github.com/multica-ai/multica>
- <https://simonwillison.net/2026/Feb/7/software-factory/> / <https://factory.strongdm.ai/products>
- <https://githits.com/software-factories/agentic-software-factory/> (Red Hat、二次情報)
- <https://github.com/awslabs/aidlc-workflows>
- <https://github.github.com/gh-aw/>
- <https://github.com/paperclipai/paperclip>
- <https://docs.devin.ai/get-started/devin-intro>
- <https://kiro.dev/autonomous-agent>
- <https://github.github.com/spec-kit/>
- <https://posthog.com/docs/self-driving>
- <https://launchdarkly.com/changelog/ai-assisted-hypothesis/>
- 二次情報のみ: Copilot coding agent、Cursor、Factory.ai、Jules、Linear、Paperclip の細部。positioning.md で断定する前に公式の文書で確かめる

## 調査2: エージェントが使う道具の安全を確かめるツール

persona インタビュー 4-16 (新しい道具は AI が検査してから人が承認し、許可リストに足す。安全を確かめる外部のツールやサービスがあれば部品として組み込む) を受けた調査。

### 候補

| 名前 | 何を検査するか | 組み込む場所 | ライセンス・費用 | 確度 |
|---|---|---|---|---|
| Cisco skill-scanner | skill の静的検査 (YARA)、シェルや Python のデータフロー解析、LLM による判定 (ローカルのモデルも可)、既知の脆弱性 | CLI、pre-commit、GitHub Actions (SARIF)。重大度で CI を落とせる | Apache-2.0。コアの解析は API キーなしで動く | 確認済み |
| Cisco mcp-scanner | MCP サーバーの tool・prompt・resource の説明の検査、説明と実装が合っているかの振る舞い解析 | CLI。オフラインのモードで CI に組み込める | Apache-2.0 | 確認済み |
| Snyk Agent Scan (旧 mcp-scan) | MCP と skill のプロンプトインジェクション、悪性コード、秘密情報、破壊的な操作 | CLI、CI | Apache-2.0。ただし判定に外部の API を使い、ツールの説明や skill の本文を外部へ送る | 確認済み |
| AgentShield | `.claude/` の設定の監査 (秘密情報、権限、hook、MCP の起動方法、CLAUDE.md のインジェクション) | CLI、CI | OSS (ライセンス未確認) | 推測寄り |
| ハッシュで固定して変更を検出するもの (AgentGate、mcp-pin など) | tool の定義をハッシュで固定し、変わったら止めて再承認を求める (承認後のすり替え対策) | CI、プロキシ | OSS。いずれも初期段階 | 推測 |
| Docker MCP Gateway、ToolHive | MCP サーバーをコンテナで分離し、通信先の許可リスト、署名の検証、秘密情報の遮断をかける | 実行時 | OSS (と商用版) | 確認済み (細部は推測) |
| Claude Code の managed settings | marketplace・プラグイン・hook・MCP サーバー・通信先を許可リストに限る。自動更新を止める。利用者の設定で上書きできない | 実行時に強制 | 製品に付属 | 確認済み |
| Codex のサンドボックス | ネットワークは既定で切り、ドメイン単位で許可する。破壊的な MCP 呼び出しは承認が必要。skill やプラグインの許可リストは見つからなかった | 実行時 | 製品に付属 | 確認済み |
| 署名と来歴 | OpenSSF Model Signing で skill のディレクトリに署名する例がある。npm provenance や Sigstore は MCP のパッケージに使える。skill の仕様自体には完全性を確かめる欄がない | 導入時 | OSS | 確認済み |
| 指針 | OWASP Top 10 for Agentic Applications 2026 (エージェントのサプライチェーン)、OWASP MCP Top 10 (beta。初回に指紋を取り、変わったら人の再承認まで使わせない方式を推奨) | 設計指針 | — | 確認済み |

### 「AI が検査 → 人が承認 → 許可リスト、ほかは遮断」に合わせた組み合わせの案

| 段階 | 部品の候補 | 役割 |
|---|---|---|
| 導入前の検査 (AI が検査する段) | Cisco skill-scanner、mcp-scanner | 外部へデータを送らずに静的解析と振る舞い解析ができる。許可リストを変える PR の必須チェックにする |
| 実行時の強制 (許可リスト以外を遮断) | Claude Code の managed settings | 許可リストの実体を「承認済みの自前 marketplace (git の commit) と managed settings」にする。人の承認は PR のマージとして記録に残る |
| 更新とすり替えの検出 | commit SHA やハッシュでの固定、差分での再承認 | skill とプラグインは自前の marketplace に取り込むか SHA で固定し、差分を PR に出す。MCP の tool 定義は指紋のロックファイルを作り、CI で差分を見る |
| 実行時の分離 (任意) | ToolHive、Docker MCP Gateway | 検査をすり抜けた悪性のサーバーから持ち出されるのを防ぐ最後の層 |

### どの部品でも埋まらない穴

- リモートの MCP サーバーは、URL で許可しても、サーバー側の実装が後から変わることを防げない
- `npx` などで起動するパッケージは、文字列の一致でしか照合されない。レジストリ側での差し替えへの防御は、ロックファイルや digest での固定に頼るしかない
- skill の署名を標準で検証する仕組みが、主要なエージェントにない
- 静的検査も LLM による検査も見逃しうる。そのため実行時の分離が欠かせない
- 許可リストにある正規の道具の出力を経由したインジェクションは、導入時の検査では防げない

### 出典

- <https://github.com/cisco-ai-defense/skill-scanner>
- <https://github.com/cisco-ai-defense/mcp-scanner>
- <https://github.com/snyk/agent-scan>
- <https://github.com/affaan-m/agentshield>
- <https://github.com/wookat/agentgate> / <https://pypi.org/project/mcp-pin/>
- <https://docs.docker.com/reference/cli/docker/mcp/gateway/run/>
- <https://docs.stacklok.com/toolhive/guides-cli/network-isolation>
- <https://code.claude.com/docs/en/managed-settings> / <https://code.claude.com/docs/en/managed-mcp> / <https://code.claude.com/docs/en/plugins/org.md>
- <https://developers.openai.com/codex/agent-approvals-security>
- <https://docs.nvidia.com/skills/signing-agent-skills>
- <https://genai.owasp.org/resource/owasp-top-10-for-agentic-applications-for-2026/>
- <https://owasp.org/www-project-mcp-top-10/>

## 調査3: 素材の組み込みとクリエイティブのチェック (F11)

positioning インタビュー Q-3 を受けた調査。ゲームでは期待が強いとみなす (Q-5)。

### 素材をプロダクトに組み込む AI

| 名前 | できること | 自律度 | 区分 | 確度 |
|---|---|---|---|---|
| Unity AI Assistant (Agent mode) | スクリプトの作成、シーンのコンポーネントの変更、Prefab の作成、変更が指示どおりかの検証。権限を3段階で選べ、変更は承認制で取り消せる (beta) | エージェント | 競合 (エンジン内で閉じる) | 確認済み |
| Unreal MCP (Epic 公式) | 素材 (テクスチャ、メッシュ、音声、DataTable など) のインポート、Actor や Blueprint の編集、スクリーンショット (Experimental) | 外部のエージェントが操作する | 部品 | 確認済み |
| Unity 公式 MCP サーバーと Claude Code 用プラグイン | 外部のエージェントからエディタを操作する (beta) | 同上 | 部品 | 推測 |
| unity-mcp (CoplayDev、MIT) | 素材のインポートと変更、モデルの取り込み、スプライトの分割、Prefab、マテリアル、UI、テストの実行など約50のツール | 同上 | 部品 | 確認済み |
| Aura (Ramen) | ゲームプレイの実装、3D モデルと音声の生成、エンジン内での検証をマルチエージェントで行う。プレイテストのエージェント (OSS) もある | 自律ループあり | 競合 | 推測 |
| Bezi | Unity の素材とシーンを索引し、自然言語で作成や更新をする | エージェント | 競合 | 推測 |
| Godot、Cocos、Blender の MCP 群 | シーン、ノード、リソースなどの操作 (コミュニティ製) | 外部のエージェントが操作する | 部品 | 推測 |
| Figma MCP と Code Connect | デザインの文脈と、コンポーネントとコードの対応をエージェントに渡す (Web やアプリ向け) | 支援 | 部品 | 推測 |

- 組み込みそのものは、競合がすでに提供していて、コモディティ化が進んでいる。ただし beta や Experimental の段階が多い
- インポート設定やアトラスなどの設定、組み込んでから見た目まで確かめる一貫した流れは未成熟 (未確認であり、ないとは断定できない)

### AI によるクリエイティブのチェック

| 名前 | 内容 | 人の関わり方 | 確度 |
|---|---|---|---|
| Applitools Eyes (MCP あり) | Visual AI で画面の差分を判定する。エージェントが検査とベースラインの管理を行える | 最終承認は人 | 推測 |
| Percy の Visual Review Agent | スクリーンショットの差分を AI が要約、分類する | 人のレビューを速くする | 推測 |
| modl.ai | 画面を見るエージェントがゲームをテストし、深刻度付きのバグ報告を出す | 必ず人が関わる | 推測 |
| 翻訳後の UI の文字のはみ出し検出 (Web やソフトウェア向け) | 文字のはみ出しや切れを検出する | — | 推測 |

- Web やアプリの画面の差分は成熟していて、エージェントとの連携にも対応している
- ゲームの素材がスタイルガイドや仕様 (解像度、形式) に合っているか、ゲーム UI の翻訳ではみ出していないか、を一貫して確かめる既製品は見つからなかった (研究段階)

### 出典

- <https://unity.com/blog/unity-ai-assistant-ask-plan-agent-mode-explained>
- <https://unity.com/blog/unity-plugin-for-claude-code>
- <https://dev.epicgames.com/documentation/unreal-engine/unreal-mcp-in-unreal-editor>
- <https://github.com/CoplayDev/unity-mcp>
- <https://gamesbeat.com/ramen-launches-aura-1-0-to-push-agentic-ai-in-game-development/>
- <https://discussions.unity.com/t/released-bezi-ai-powered-game-development-assistant-for-unity/1708451>
- <https://github.com/hi-godot/godot-ai> / <https://github.com/ahujasid/blender-mcp>
- <https://www.figma.com/blog/design-context-everywhere-you-build/>
- <https://applitools.com/blog/add-visual-testing-to-your-ai-workflow-with-the-applitools-mcp-server/>
- <https://www.browserstack.com/docs/percy/ai-agents/visual-review-agent/overview>
- <https://gamedev.net/news/5371-we-view-ai-as-a-sliding-scale-there-will-always-be-a-human-in-the-loop-thats/>
