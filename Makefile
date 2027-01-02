# 手元での操作は、この Makefile から行う (`make help` で一覧)。
# Elixir や iex を手元で直接動かさず、docker compose (compose.yaml) のコンテナの中で動かす。
# 文書のチェックも、CI (.github/workflows/ci.yml) と同じ版の道具をコンテナで動かす。

COMPOSE := docker compose
RUN     := $(COMPOSE) run --rm app

# 文書のチェックに使う道具の版 (ci.yml とそろえる)
MARKDOWNLINT_IMAGE := davidanson/markdownlint-cli2:v0.24.2
LYCHEE_IMAGE       := lycheeverse/lychee:0.24.2
GITLEAKS_IMAGE     := ghcr.io/gitleaks/gitleaks:v8.30.1
# ci.yml の actionlint とそろえる (ダイジェストで固定)
ACTIONLINT_IMAGE   := rhysd/actionlint:1.7.12@sha256:b1934ee5f1c509618f2508e6eb47ee0d3520686341fec936f3b79331f9315667
YQ_IMAGE           := mikefarah/yq:4.55.1@sha256:fa87b3ad7c976c0bed64906caf15d7038da29b47d70259a613aa7694de6dc71b
DOCKER_RUN_REPO    := docker run --rm -v "$(CURDIR)":/repo -w /repo
# 起動のたびに読む文書 (CLAUDE.md と取り込むファイル) の字数の上限 (ci.yml の docs size とそろえる)
PRELOADED_DOCS_LIMIT := 25000

.DEFAULT_GOAL := help
.PHONY: help setup build deps iex shell compile format test version audit check count-records count-activity fetch-brain-data prune-branches docs-check docs-size docs-lint links links-external secrets workflows-lint clean

help: ## 操作の一覧を出す
	@grep -E '^[a-z-]+:.*## ' $(MAKEFILE_LIST) | awk -F':.*## ' '{printf "  make %-15s %s\n", $$1, $$2}'

# アプリ (app/)

setup: build deps ## 最初に一度だけ動かす (コンテナを作り、依存を入れる)

build: ## コンテナのイメージを作る (app/Dockerfile を変えたら動かす)
	$(COMPOSE) build

deps: ## 依存を入れる (mix.lock のとおり)
	$(RUN) mix deps.get

iex: ## iex を開く (iex -S mix)
	$(RUN) iex -S mix

shell: ## コンテナの中のシェルを開く
	$(RUN) bash

compile: ## コンパイルする (警告はエラー)
	$(RUN) mix compile --warnings-as-errors

format: ## コードの書式を直す
	$(RUN) mix format

test: ## テストを動かす (テストのコードの警告もエラー。mix test の引数は ARGS。例: ARGS="--seed 123")
	$(RUN) mix test --warnings-as-errors $(ARGS)

version: ## BrainCase の版を出す (mix brain_case.version。使い方は mix brain_case.version --help)
	$(RUN) mix brain_case.version

audit: ## 依存するライブラリの脆弱性 (Hex のセキュリティ勧告) と、取り下げられた依存を調べる
	$(RUN) mix hex.audit

check: ## CI (elixir.yml) と同じ品質ゲートを動かす (format、警告、credo、dialyzer、依存の脆弱性、テストとカバレッジ)
	$(RUN) mix check

# 記録だけのブランチ brain-data の記録 (工場の実行の記録と利用状況。templates/brain/README.md の「工場の実行の記録」と「利用状況」)

# 記録を取り出す場所。コンテナは app/ だけを見るので、app/ の下に置く (app/tmp は git に入れない)
BRAIN_DATA_DIR := app/tmp/brain-data
# コンテナの中での、記録のディレクトリ (app/ からの相対のパス)
BRAIN_DATA_IN_APP := $(patsubst app/%,%,$(BRAIN_DATA_DIR))/brain/data

count-records: ## 工場の実行の記録を数える (FROM と TO に UTC の時刻。例: FROM=2027-01-01T00:00:00Z TO=2027-02-01T00:00:00Z)
	@[ -n "$(FROM)" ] && [ -n "$(TO)" ] || { echo "FROM と TO が要る (例: make count-records FROM=2027-01-01T00:00:00Z TO=2027-02-01T00:00:00Z)"; exit 1; }
	@$(MAKE) --no-print-directory fetch-brain-data
	$(RUN) mix brain_case.factory.count_records --data-dir $(BRAIN_DATA_IN_APP) --from $(FROM) --to $(TO) \
		--output tmp/count-records.json
	@cat app/tmp/count-records.json; echo

count-activity: ## 利用状況を数える (FROM と TO に UTC の時刻。例: FROM=2027-01-01T00:00:00Z TO=2027-02-01T00:00:00Z)
	@[ -n "$(FROM)" ] && [ -n "$(TO)" ] || { echo "FROM と TO が要る (例: make count-activity FROM=2027-01-01T00:00:00Z TO=2027-02-01T00:00:00Z)"; exit 1; }
	@$(MAKE) --no-print-directory fetch-brain-data
	$(RUN) mix brain_case.factory.count_activity --data-dir $(BRAIN_DATA_IN_APP) --from $(FROM) --to $(TO) \
		--output tmp/count-activity.json
	@cat app/tmp/count-activity.json; echo

# 記録だけのブランチを取り出す (数える操作が共通で使う)
fetch-brain-data:
	git fetch --quiet origin brain-data
	rm -rf $(BRAIN_DATA_DIR) && mkdir -p $(BRAIN_DATA_DIR)
	git archive FETCH_HEAD brain/data | tar -x -C $(BRAIN_DATA_DIR)

# 手元のブランチ

# マージ済みの作業ブランチを消す。作業の PR は Squash でマージするので、git は手元のブランチをマージ済みと見なさず、
# git branch -d では消えない。リモートで消えた (upstream が gone の) ブランチのうち、そのブランチから develop へ出した PR が
# マージ済みで、その PR の最後のコミットが手元のブランチの先頭と同じものだけを、git branch -D で消す。
# git だけでは、Squash でマージしたブランチと、マージせずにリモートで消したブランチを見分けられないので、
# この操作だけは手元の gh で PR を確かめる (#172)。gh は、ループの標準入力を読まないよう /dev/null をつなぐ。
# 別の作業ツリーで取り出しているブランチは git branch -D が失敗するので、消さなかったものとして出す。
# gh か git branch -D が失敗したら、最後まで見てから 1 で終わる (確かめられなかったものや、消せなかったものが残ったと分かるように)。
# マージ済みの PR がないなど、決まりどおりに消さなかったものは失敗にしない。
# 同じ名前のタグがあっても、ブランチを読むようにする。ブランチの名前は refname:lstrip=2 で読み (refname:short は heads/ を付ける)、
# 手元の先頭は refs/heads/ を付けて読む (付けないと、git はタグのほうを読む)。
prune-branches: ## マージ済みの手元の作業ブランチを消す (gh が要る。develop への PR がマージ済みで、その最後のコミットが手元の先頭と同じものだけ)
	@command -v gh >/dev/null || { echo "gh が要る (PR がマージ済みかを確かめるため)"; exit 1; }
	git fetch --prune --quiet origin
	@current=$$(git branch --show-current); \
	git for-each-ref --format='%(refname:lstrip=2) %(upstream:track)' refs/heads | \
	{ failed=0; while read -r branch track; do \
		[ "$$track" = "[gone]" ] || continue; \
		case "$$branch" in develop|main) continue ;; esac; \
		if [ "$$branch" = "$$current" ]; then echo "消さない: $$branch (今いるブランチ)"; continue; fi; \
		if ! heads=$$(gh pr list --head "$$branch" --base develop --state merged --json headRefOid --jq '.[].headRefOid' </dev/null); then \
			echo "消さない: $$branch (gh で PR を確かめられなかった)"; failed=1; continue; \
		fi; \
		if [ -z "$$heads" ]; then echo "消さない: $$branch (マージ済みの PR がない)"; continue; fi; \
		if ! printf '%s\n' "$$heads" | grep -qx "$$(git rev-parse "refs/heads/$$branch")"; then \
			echo "消さない: $$branch (手元の先頭が、マージした PR の最後のコミットと違う。push していないコミットがあるかもしれない)"; \
			continue; \
		fi; \
		git branch -D "$$branch" || { echo "消さない: $$branch (git branch -D が失敗した。別の作業ツリーで取り出しているかもしれない)"; failed=1; }; \
	done; exit $$failed; }

# 文書と秘密の情報 (ci.yml と同じもの)

docs-check: docs-lint links secrets docs-size workflows-lint ## 文書のチェックをまとめて動かす (外のリンクは除く。ワークフローとシェルスクリプトの検査を含む)

docs-size: ## 起動のたびに読む文書 (CLAUDE.md と取り込むファイル) の字数が、上限の中かを確かめる
	# コンテナは app/ だけを見るので、リポジトリの直下を読み取り専用でつなぐ
	$(COMPOSE) run --rm -v "$(CURDIR)":/repo:ro app mix brain_case.docs.check_preloaded_size --root /repo --limit $(PRELOADED_DOCS_LIMIT)

docs-lint: ## Markdown の書式を確かめる
	docker run --rm -v "$(CURDIR)":/workdir $(MARKDOWNLINT_IMAGE)

links: ## リポジトリの中のリンクを確かめる
	$(DOCKER_RUN_REPO) $(LYCHEE_IMAGE) --no-progress --root-dir /repo --offline './**/*.md'

links-external: ## 外のサイトへのリンクを確かめる
	$(DOCKER_RUN_REPO) $(LYCHEE_IMAGE) --no-progress --scheme https --scheme http './**/*.md'

secrets: ## 秘密の情報を探す (履歴すべて)
	$(DOCKER_RUN_REPO) $(GITLEAKS_IMAGE) git --redact --no-banner --exit-code 1 .

workflows-lint: ## ワークフロー (actionlint) と、.github/scripts のシェルスクリプトと .github/actions の下の Action の run (actionlint のイメージの shellcheck) を確かめる
	$(DOCKER_RUN_REPO) $(ACTIONLINT_IMAGE)
	docker run --rm -v "$(CURDIR)":/mnt -w /mnt --entrypoint shellcheck $(ACTIONLINT_IMAGE) .github/scripts/*.sh
	.github/scripts/check-action-scripts.sh "$(YQ_IMAGE)" "$(ACTIONLINT_IMAGE)"

# 片付け

clean: ## コンテナと、依存とビルドの結果のボリュームを消す (次は make setup から)
	$(COMPOSE) down --volumes --remove-orphans
