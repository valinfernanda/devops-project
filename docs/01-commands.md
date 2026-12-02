# Phase 1 commands: app + Docker + Compose (cheat sheet)

Short version of [01-app-docker.md](01-app-docker.md): only the commands, grouped by what you want to do.
Run everything **inside Ubuntu (WSL)**, in the **project root**, unless noted.

## ▶️ Start

```bash
# Once: create .env with a random DB password (never committed)
cp .env.example .env
sed -i "s/^POSTGRES_PASSWORD=.*/POSTGRES_PASSWORD=$(openssl rand -hex 16)/" .env
git check-ignore -q .env && echo "ignored by git: OK"

# Every time
docker compose config --quiet && echo valid     # check compose.yaml + .env
docker compose up -d --build                    # db → migrate → api, in the background
docker compose ps -a                            # api "healthy", migrate "Exited (0)" = OK
```

## ✅ Check it works (smoke test)

```bash
curl -s localhost:8000/health        # {"status":"ok",...}        process alive
curl -s localhost:8000/ready         # {"status":"ready"}         database reachable
curl -s -X POST localhost:8000/tasks -H "Content-Type: application/json" -d '{"title":"Learn Docker"}'
curl -s localhost:8000/tasks         # the list
docker compose run --rm --no-deps migrate alembic current   # DB schema version → 0001 (head)
```

## 🧪 Tests

```bash
docker compose run --rm tests                                   # unit + integration (own test DB)
docker build -q --target test -t taskapi:test app               # build the test image only
docker run --rm taskapi:test pytest -m "not integration" -q     # unit tests only, no DB
docker compose rm -sf test-db                                   # remove ONLY the test DB afterwards
```

## 📜 Logs

```bash
docker compose logs api --tail 20     # last 20 lines
docker compose logs -f api            # follow live (Ctrl+C to stop watching)
docker compose logs migrate           # did the migration work?
```

## 🔁 After a code change

```bash
docker compose up -d --build api      # rebuild + restart only the API
docker compose restart api            # restart without rebuilding
```

## ⏹️ Stop

| Command | Containers | Data (volume `db-data`) |
|---|---|---|
| `docker compose stop` | stopped, kept | ✅ kept |
| `docker compose start` | started again | ✅ kept |
| `docker compose down` | removed | ✅ kept |
| `docker compose down -v` | removed | ❌ **deleted** (the database is gone) |

## 🐳 Images and cleanup

```bash
docker build -t taskapi:local app      # build the production image (app/Dockerfile)
docker images | grep taskapi           # sizes
docker container prune                 # delete stopped containers (asks y/N)
docker image prune                     # delete dangling images (asks y/N)
```

## 🧯 Quick fixes

| Problem | Command |
|---|---|
| API not healthy | `docker compose logs api --tail 30` |
| `/ready` returns 503 | `docker compose ps db` (database down?) → `docker compose start db` |
| Port 8000 already in use | Change the LEFT number in `ports:` of `compose.yaml` |
| Start completely fresh (⚠️ deletes data) | `docker compose down -v && docker compose up -d --build` |
