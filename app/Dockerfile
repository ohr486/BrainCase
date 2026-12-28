# 手元で BrainCase を動かすためのコンテナ (docker compose から使う。操作はリポジトリの直下の Makefile から)
# イメージの Elixir と Erlang/OTP の版は app/.tool-versions とそろえる (CI の elixir.yml が、ずれていないかを確かめる)
FROM hexpm/elixir:1.20.5-erlang-29.2.1-ubuntu-noble-20261214

# git: mix deps.audit が、脆弱性のデータベースを git で取りに行くため
RUN apt-get update \
  && apt-get install -y --no-install-recommends git ca-certificates \
  && rm -rf /var/lib/apt/lists/*

RUN mix local.hex --force && mix local.rebar --force

WORKDIR /app
