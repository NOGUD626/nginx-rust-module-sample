.PHONY: build up down logs test

# イメージをビルド (初回は nginx ソースビルドで数分かかる)
build:
	docker compose build

# バックグラウンド起動
up:
	docker compose up -d

# 停止 & 後片付け
down:
	docker compose down

# nginx のログを追う
logs:
	docker compose logs -f

# 動作確認: curl UA は 403、その他 UA は 200、/open は常に 200
test:
	@echo "== 1) User-Agent: curl    -> 403 期待 =="
	@curl -s -o /dev/null -w "   status=%{http_code}\n" http://localhost:8000/
	@echo "== 2) User-Agent: Mozilla -> 200 期待 =="
	@curl -s -o /dev/null -A "Mozilla/5.0" -w "   status=%{http_code}\n" http://localhost:8000/
	@echo "== 3) /open (curl off)    -> 200 期待 =="
	@curl -s -o /dev/null -A "curl/8.0" -w "   status=%{http_code}\n" http://localhost:8000/open
