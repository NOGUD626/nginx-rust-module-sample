# ngx-rust-docker — Rust で書く nginx 動的モジュールの最小サンプル

[`nginx/ngx-rust`](https://github.com/nginx/ngx-rust) (公式 SDK, **crates.io 安定版 v0.5.0**) を使い、
nginx の動的モジュールを **Rust で書いて Docker だけでビルド & 実行**するサンプル。
ビルド〜起動〜`curl` 動作確認まで実機検証済み。

## 何をするモジュールか

`curl on;` を指定した location で、`User-Agent` が `curl` で始まるリクエストを
**403 Forbidden** で弾く access フェーズのモジュール。それ以外はそのまま通す。

| リクエスト | 結果 | 意味 |
|---|---|---|
| `curl http://localhost:8000/` (UA=curl) | **403** | モジュールがブロック |
| ブラウザ等 (UA≠curl) で `/` | **200** | 素通し → Welcome ページ |
| `/open` (`curl off;`) | **200** | off の location なので誰でも通過 |

## ディレクトリ構成

```
ngx-rust-docker/
├── Cargo.toml          # cdylib + features (vendored / export-modules), edition 2021
├── src/lib.rs          # モジュール本体 (公式 examples/curl.rs v0.5.0 ベース)
├── nginx.conf          # load_module で読み込む最小設定 (volume mount)
├── Dockerfile          # マルチステージ (build: rust:slim / runtime: nginx:1.28.3)
├── docker-compose.yml  # :8000 公開 + nginx.conf を volume mount
├── Makefile            # build / up / test / down
└── README.md
```

## 使い方

```sh
cd ~/Desktop/sandbox/ngx-rust-docker

make build      # 1. ビルド (初回は nginx 1.28.3 のソースビルドで数分)
make up         # 2. 起動
make test       # 3. 動作確認 (403 / 200 / 200 を表示)
make down       # 4. 後片付け
```

手動で叩く場合:

```sh
curl -i http://localhost:8000/                  # 403 (UA が curl のため)
curl -i -A "Mozilla/5.0" http://localhost:8000/ # 200
```

`nginx.conf` は volume mount しているので、編集後は再ビルド不要:

```sh
docker compose restart nginx
```

## 仕組みのポイント

### 1. バージョン整合 (最重要)

nginx の動的モジュールは、モジュール側とロードする nginx の
**バージョン・ビルド構成のシグネチャが一致しないとロードを拒否**される。
本サンプルは次の2つを `1.28.3` で揃えている:

- `Cargo.toml` の `vendored` feature → nginx **1.28.3** のソースを取得・ビルドしてリンク
  (ngx 0.5.0 が固定する nginx バージョン。`nginx-src` の `1.28.5+1.28.3` がそれ)
- runtime の `nginx:1.28.3-trixie` 公式イメージ

バージョンを変えるときは `docker-compose.yml` の `NGX_VERSION` を変更する
(SDK 更新で vendored の nginx バージョンが上がったら、それに追従させる)。

### 2. feature の役割

| feature | 定義元 | 役割 |
|---|---|---|
| `vendored` | ngx クレート | nginx ソースを自動取得・ビルド (環境構築不要) |
| `std` | ngx クレート | 標準ライブラリ API |
| `export-modules` | **本 crate** | cargo 単体ビルドで `ngx_modules` テーブルを自前生成 (nginx ビルドシステム外で必須) |

### 3. フェーズの罠 (return 200 を使わない理由)

`return 200 ...` は **rewrite フェーズ**で応答を完結させるため、その後の
**access フェーズ**にある curl ブロック handler に到達しない。
そのため本サンプルは静的ファイル配信 (content フェーズ) で応答し、
その手前の access フェーズでブロックを効かせている。

```
REWRITE (return はここで終了) -> ... -> ACCESS (curl handler) -> CONTENT (静的配信)
       ↑ ここで返すと handler に届かない
```

## 自前ロジックへの改造ポイント

`src/lib.rs` の `http_request_handler!(curl_access_handler, ...)` のクロージャを書き換える。

```rust
http_request_handler!(curl_access_handler, |request: &mut http::Request| {
    // ここに独自の判定を書く。
    // 例: 特定パス・ヘッダ・UA で 403 / リダイレクト / 素通し など
    core::Status::NGX_DECLINED // 素通し (後続フェーズへ)
});
```

- フェーズを変える: `postconfiguration` 内の `ngx_http_phases_NGX_HTTP_ACCESS_PHASE` を別フェーズに
- ディレクティブを増やす: `NGX_HTTP_CURL_COMMANDS` に `ngx_command_t` を追加

## 補足: 安定版 (0.5.0) と main の違い

GitHub main は handler 登録が新 API (`HttpRequestHandler` trait / `add_phase_handler`) に
変わっており、crates.io の 0.5.0 とは非互換。本サンプルは **0.5.0 に合わせている**
(0.5.0 は `http_request_handler!` マクロ + `ngx_array_push` で手動登録)。
最新 main を使うなら `Cargo.toml` を git 依存に変更し、handler 部分を main 版に差し替える。

## 参考

- [nginx/ngx-rust](https://github.com/nginx/ngx-rust) / [examples](https://github.com/nginx/ngx-rust/tree/main/examples)
- [ngx crate docs](https://docs.rs/ngx/latest/ngx/)
