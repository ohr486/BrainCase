# 手元での操作は、この Makefile から行う (`make help` で一覧)。
# Elixir や iex を手元で直接動かさず、docker compose (compose.yaml) のコンテナの中で動かす。
# 文書のチェックも、CI (.github/workflows/ci.yml) と同じ版の道具をコンテナで動かす。

COMPOSE := docker compose
RUN     := $(COMPOSE) run --rm app

# 文書のチェックに使う道具の版 (ci.yml とそろえる)
MARKDOWNLINT_IMAGE := davidanson/markdownlint-cli2:v0.24.2
LYCHEE_IMAGE       := lycheeverse/lychee:0.24.2
GITLEAKS_IMAGE     := ghcr.io/gitleaks/gitleaks:v8.30.1
DOCKER_RUN_REPO    := docker run --rm -v "$(CURDIR)":/repo -w /repo

.DEFAULT_GOAL := help
.PHONY: help setup build deps iex shell compile format test version audit check count-records docs-check docs-lint links links-external secrets clean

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

test: ## テストを動かす (テストのコードの警告もエラー)
	$(RUN) mix test --warnings-as-errors

version: ## BrainCase の版を出す (mix brain_case.version。使い方は mix brain_case.version --help)
	$(RUN) mix brain_case.version

audit: ## 依存するライブラリの脆弱性 (Hex のセキュリティ勧告) と、取り下げられた依存を調べる
	$(RUN) mix hex.audit

check: ## CI (elixir.yml) と同じ品質ゲートを動かす (format、警告、credo、dialyzer、依存の脆弱性、テストとカバレッジ)
	$(RUN) mix check

# 工場の実行の記録 (記録だけのブランチ brain-data。templates/brain/README.md の「工場の実行の記録」)

# 記録を取り出す場所。コンテナは app/ だけを見るので、app/ の下に置く (app/tmp は git に入れない)
BRAIN_DATA_DIR := app/tmp/brain-data
# コンテナの中での、記録のディレクトリ (app/ からの相対のパス)
BRAIN_DATA_IN_APP := $(patsubst app/%,%,$(BRAIN_DATA_DIR))/brain/data

count-records: ## 工場の実行の記録を数える (FROM と TO に UTC の時刻。例: FROM=2027-01-01T00:00:00Z TO=2027-02-01T00:00:00Z)
	@[ -n "$(FROM)" ] && [ -n "$(TO)" ] || { echo "FROM と TO が要る (例: make count-records FROM=2027-01-01T00:00:00Z TO=2027-02-01T00:00:00Z)"; exit 1; }
	git fetch --quiet origin brain-data
	rm -rf $(BRAIN_DATA_DIR) && mkdir -p $(BRAIN_DATA_DIR)
	git archive FETCH_HEAD brain/data | tar -x -C $(BRAIN_DATA_DIR)
	$(RUN) mix brain_case.factory.count_records --data-dir $(BRAIN_DATA_IN_APP) --from $(FROM) --to $(TO) \
		--output tmp/count-records.json
	@cat app/tmp/count-records.json; echo

# 文書と秘密の情報 (ci.yml と同じもの)

docs-check: docs-lint links secrets ## 文書のチェックをまとめて動かす (外のリンクは除く)

docs-lint: ## Markdown の書式を確かめる
	docker run --rm -v "$(CURDIR)":/workdir $(MARKDOWNLINT_IMAGE)

links: ## リポジトリの中のリンクを確かめる
	$(DOCKER_RUN_REPO) $(LYCHEE_IMAGE) --no-progress --root-dir /repo --offline './**/*.md'

links-external: ## 外のサイトへのリンクを確かめる
	$(DOCKER_RUN_REPO) $(LYCHEE_IMAGE) --no-progress --scheme https --scheme http './**/*.md'

secrets: ## 秘密の情報を探す (履歴すべて)
	$(DOCKER_RUN_REPO) $(GITLEAKS_IMAGE) git --redact --no-banner --exit-code 1 .

# 片付け

clean: ## コンテナと、依存とビルドの結果のボリュームを消す (次は make setup から)
	$(COMPOSE) down --volumes --remove-orphans
