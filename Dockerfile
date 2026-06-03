# syntax=docker/dockerfile:1
#
# ngx-rust 動的モジュールを Docker だけでビルド & 実行するマルチステージ構成。
#
#  [build stage]  rust:slim で .so をビルド (nginx 1.28.3 を vendored でビルド)
#       │ libngx_curl.so
#       ▼
#  [runtime stage] 同じ nginx 1.28.3 公式イメージに .so を載せて起動
#
# NGX_VERSION は「vendored がビルドする nginx」と「runtime の nginx イメージ」で
# 必ず一致させること (一致しないと load_module 時にシグネチャ不一致で弾かれる)。

ARG NGX_VERSION=1.28.3
ARG DEBIAN_RELEASE=trixie

# ---------- build stage ----------
FROM rust:slim-${DEBIAN_RELEASE} AS build

# nginx のソースビルド + bindgen に必要なツール一式
RUN apt-get update && apt-get install -y --no-install-recommends \
        build-essential \
        libclang-dev \
        libpcre2-dev \
        libssl-dev \
        zlib1g-dev \
        pkg-config \
        git grep gawk gnupg2 sed make \
        ca-certificates \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /project
COPY Cargo.toml ./
COPY src ./src

# vendored により nginx 1.28.3 を取得・ビルドし、それにリンクした cdylib を生成
RUN cargo build --release

RUN mkdir -p /out && cp target/release/libngx_curl.so /out/

# ---------- runtime stage ----------
ARG NGX_VERSION
ARG DEBIAN_RELEASE
FROM nginx:${NGX_VERSION}-${DEBIAN_RELEASE}

# ビルドした動的モジュールと設定を配置
COPY --from=build /out/libngx_curl.so /etc/nginx/modules/
COPY nginx.conf /etc/nginx/nginx.conf

EXPOSE 8000
