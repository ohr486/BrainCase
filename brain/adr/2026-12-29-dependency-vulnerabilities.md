# Elixir の依存するライブラリの脆弱性を、CI の mix hex.audit で止め、Dependabot の version updates で上げる

## 状態と日付

- 状態: 承認
- 提案した日: 2026-12-29
- 承認した日: 2026-12-29 (#25)
- 置き換えた先: —

## 背景

[quality.md](../../docs/policy/quality.md) の品質ゲートは、依存するライブラリの脆弱性について「直す PR を自動で作る仕組みを有効にする」を既定にしている。BrainCase では、GitHub の Dependabot security updates を有効にした (2026-12-29、[Issue #2](https://github.com/ohr486/BrainCase/issues/2) の Step 2)。

ところが、GitHub の公式のドキュメントで確かめると (2026-12-29)、Elixir の依存には効いていなかった。

- 依存のグラフは Hex (`mix.exs`、`mix.lock`) を読まない。対応するエコシステムの一覧に Hex がなく、実際に、依存のグラフに `app/mix.lock` の依存は出ていなかった
- Dependabot は、Hex について version updates (新しい版に上げる PR) には対応しているが、security updates (脆弱性を直す PR) には対応していない
- Dependabot の version updates は、mix の間接の依存 (直接入れていない依存) を上げない (間接の依存を上げる設定に、mix が対応していない)

[技術スタックの ADR](2026-12-28-tech-stack.md) の品質ゲートの道具には、依存の脆弱性の道具がない。この ADR で、それを決める。

## 照らした基準

| 基準 | 当たるか、どう判断したか |
|---|---|
| constraints (越えてはいけない線) | 依存を上げる PR も、ほかの PR と同じ品質ゲートを通し、人がマージする。S-2 の例外 (パッチ版の自動の更新) を超える更新も含むので、自動ではマージしない。ワークフローと Dependabot の設定の変更は、A-2 で人がレビューする |
| クオリティ (品質基準) | 脆弱性のある依存を、CI で止める。止める道具は、Hex の情報を取れないときにも失敗で終わる (素通りしない) ものにする。直す PR は、直接の依存は Dependabot が作り、間接の依存は週に1回の検査が落ちたときに Issue で知らせて、人かエージェントが作る。間接の依存の分は、quality.md の既定 (直す PR を自動で作る) を満たせないので、Issue で知らせることで補う |
| non-goals (扱わない領域、部品に任せるもの) | 脆弱性のデータベースと検出は、部品 (Hex) に任せる。自前で作らない |
| バリュー (1位から順に) | 1位「小さく試して測る」: 2つの道具を、脆弱性のある版を入れた試しのコピーで比べて選んだ (下の選択肢)。5位「既存を組み合わせる」: Hex 本体の機能と、Dependabot の version updates を組み合わせる |
| positioning (同質化と差別化) | 当たらない (BrainCase 自身の開発の道具) |

## 選択肢

| 選択肢 | 良い点 | 悪い点 |
|---|---|---|
| `mix hex.audit` (Hex 本体) | Hex 2.8 から、取り下げに加えて、Hex のセキュリティ勧告 (EEF の CNA が出すもの) も見る。脆弱性のある plug 1.13.0 を入れた試しで、plug の勧告6件と、間接の依存 plug_crypto の勧告も見つけた。Hex の情報を取れないときは失敗で終わる。依存を足さなくてよい | Hex の版に依存する (CI は setup-beam が入れる Hex、手元はイメージを作った時点の Hex)。取り下げ (脆弱性ではないもの) でも止まる |
| `mix_audit` (`mix deps.audit`) | GitHub Advisory Database から作られたデータを使う | 同じ試しで、plug の1件だけを見つけ、plug_crypto は見つけなかった。データベースを git で取りに行けないと、脆弱性があっても成功で終わる (通信を切ったコンテナで確かめた)。依存が3つ増え、手元のコンテナに git が要る |
| 依存のグラフに送る (dependency submission API) | Dependabot の通知が届くようになる | 送る仕組みを自前で作って持つ。それでも、Hex の security updates (直す PR) は作られない |
| 自前で作る | — | non-goals の「自前で作ることを考える条件」に当たらない (部品で要件を満たせる) |

## 決定

- CI の `elixir / audit` で `mix hex.audit` を動かし、脆弱性のある依存と、取り下げられた依存で止める。PR、develop と main への push、週に1回 (schedule) で動かす。develop と main の必須のチェックにする
- 週に1回の実行で `elixir / audit` が落ちたら、ワークフローが Issue (作業のテンプレートと同じ見出し、`type:task`) を作る。同じ題の Issue が開いていれば、コメントを足す。このジョブにだけ `issues: write` を与える
- Dependabot の version updates (`.github/dependabot.yml`) で、mix の直接の依存と、ワークフローの Action を週に1回上げる。手元のコンテナのイメージ (`app/Dockerfile`) は、`app/.tool-versions` とそろえる必要があるので、対象にしない
- Dependabot security updates は有効のままにする (GitHub Actions には効くため)
- 取り下げも止める。取り下げは脆弱性ではないが、作者が使わないように勧めているものなので、気づけるようにする
- 直す版がない勧告や、すぐには直せない取り下げは、`app/mix.exs` の `:hex` の設定で無視できる。無視は「品質ゲートを緩める変更」([quality.md](../../docs/policy/quality.md)) として扱う。理由と見直す時期をコメントに書き、PR で人が承認する

## 結果

- Elixir の依存の脆弱性が、CI で止まるようになる。Hex の情報を取れないときも止まるので、素通りしない
- 勧告が1件出ると、直すか無視を人が承認するまで、文書だけの PR も含めて、develop と main へのすべての PR が止まる
- 間接の依存の脆弱性は、直す PR が自動では作られない。週に1回の Issue で知らせ、人かエージェントが `mix deps.update <名前>` の PR を出す
- GitHub の仕様で、public のリポジトリに60日間動きがないと、schedule は自動で止まる。そのときは、ワークフローを有効にし直す

## 見直す条件

- Dependabot か依存のグラフが Hex に対応したとき
- `mix hex.audit` が見逃した脆弱性が見つかったとき
- 取り下げで止まることが、作業を止めすぎているとデータで分かったとき
