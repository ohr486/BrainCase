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
- 書くのは記録のワークフローだけにし、ruleset で、工場のエージェントが書き換えられないようにする。工場が自分の指標を書き換えると、自律度の昇格の判断が狂うため
- 人を表すものは、アカウント名ではなく役目 (人、工場、手元のエージェント) だけを残す (constraints.md の A-6)
- ファイルの形式と項目は、BrainCase が実行ごとの記録を作るとき ([roadmap.md](../../brain/plan/roadmap.md) の M2 の「データを取る仕組み」) に決め、ここに書く
