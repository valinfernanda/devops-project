# Phase 1 commands: app + Docker + Compose (cheat sheet)

Every command from [01-app-docker.md](01-app-docker.md), step by step. Each line has a comment that says what it
does, and each step ends with **✅ Expect**: what you should see if it worked.
Run everything **inside Ubuntu (WSL)**, in the **project root**, unless the step says `app/`.

## ⚡ Daily quick start

```bash
docker compose up -d --build     # start db → migrate → api in the background
docker compose ps -a             # check the status of every container
curl -s localhost:8000/health    # is the API alive?
docker compose stop              # stop everything at the end of the day (data kept)
```

✅ Expect: `api` is `healthy`, `migrate` is `Exited (0)`, and `/health` returns `{"status":"ok",...}`.

---

## Step 1.4: Database migrations (Alembic)

These run inside the API image. In practice the `migrate` container runs them for you (Step 1.10).

```bash
alembic upgrade head     # apply all migrations that haven't run yet ("head" = newest)
alembic current          # show which migration the database is on now
alembic downgrade -1     # undo the last migration (one step back)
```

✅ Expect: `alembic current` prints `0001 (head)`.

## Step 1.5: Lock the dependency versions (in `app/`)

```bash
# Use a throwaway Python container to turn requirements.in into requirements.txt (exact pinned versions)
docker run --rm -v "$PWD:/work" -w /work python:3.13-slim sh -c "
  pip install -q pip-tools &&
  pip-compile -q --strip-extras --no-header --output-file requirements.txt     requirements.in &&
  pip-compile -q --strip-extras --no-header --output-file requirements-dev.txt requirements-dev.in"
```

✅ Expect: `requirements.txt` and `requirements-dev.txt` are updated. Check with `git diff app/requirements*.txt`.

## Step 1.9: Build the image: naive vs good Dockerfile (in `app/`)

```bash
docker build -f Dockerfile.naive -t taskapi:naive .     # build the bad example (-f = which file, -t = name:tag)
docker build -t taskapi:local .                          # build the real image from the normal Dockerfile
docker images | grep taskapi                             # compare the sizes of both images

echo "# cache test" >> taskapi/main.py                   # fake a 1-line code change
docker build -f Dockerfile.naive -t taskapi:naive .      # rebuild the naive one: slow, everything re-installs
docker build -t taskapi:local .                          # rebuild the good one: fast, cached layers reused

docker run --rm --entrypoint "" taskapi:local sh -c "id -un"   # which user runs inside the container?
docker history -q taskapi:local | wc -l                        # count the image layers
docker inspect --format "{{json .Config.Cmd}}" taskapi:local   # show the command the container starts with
```

✅ Expect: `taskapi:local` is much smaller than `taskapi:naive`, and its rebuild takes seconds. `id -un` prints
`app`, not `root`. Remove the test line afterwards: `git checkout taskapi/main.py`.

## Step 1.10: Start the whole stack with Compose

```bash
cp .env.example .env                                   # once: create your own settings file
sed -i "s/^POSTGRES_PASSWORD=.*/POSTGRES_PASSWORD=$(openssl rand -hex 16)/" .env   # once: random DB password
git check-ignore -q .env && echo "ignored by git: OK"  # make sure .env can never be committed
docker compose config --quiet && echo valid            # check compose.yaml + .env for mistakes
docker compose up -d --build                           # build the images and start everything in the background
docker compose ps -a                                   # status of every container (-a = include stopped ones)
docker compose logs migrate                            # only if migrate is NOT Exited (0): read why it failed
```

✅ Expect: `ignored by git: OK`, then `valid`. In `ps -a`: `db` and `api` are `healthy`, `migrate` is
`Exited (0)` (finished OK). Any other number, like `Exited (1)`, means the migration failed: read its log.

## Step 1.11: Smoke test the API

```bash
docker compose run --rm --no-deps migrate alembic current   # which migration is the DB on?
curl -s localhost:8000/health                               # liveness: is the process alive?
curl -s localhost:8000/ready                                # readiness: can it reach the database?
curl -s -X POST localhost:8000/tasks -H "Content-Type: application/json" -d '{"title":"Learn Docker"}'   # create a task
curl -s -X PATCH localhost:8000/tasks/1 -H "Content-Type: application/json" -d '{"done":true}'          # mark task 1 done
curl -s -X POST localhost:8000/tasks -H "Content-Type: application/json" -d '{"title":""}'              # invalid input on purpose
curl -s localhost:8000/tasks/999                            # a task that doesn't exist, on purpose
docker compose logs api --no-log-prefix --tail 8            # the last 8 lines of the API's log
```

✅ Expect, in order:

| Command | Answer |
|---|---|
| `alembic current` | `0001 (head)` |
| `/health` | `{"status":"ok","version":"dev"}` |
| `/ready` | `{"status":"ready"}` |
| POST | `{"id":1,"title":"Learn Docker","done":false,...}` |
| PATCH | `{"id":1,...,"done":true,...}` |
| Empty title | `string_too_short` error (HTTP 422) |
| `/tasks/999` | `{"detail":"task not found"}` (HTTP 404) |
| Logs | One line per request you just made |

## Step 1.12: Liveness vs readiness (stop the database)

```bash
docker compose stop db                                       # turn the database off
curl -s -w "  [HTTP %{http_code}]" localhost:8000/health     # still alive? (-w prints the HTTP code)
curl -s -w "  [HTTP %{http_code}]" localhost:8000/ready      # still ready?
docker compose start db                                      # turn the database back on
curl -s -w "  [HTTP %{http_code}]" localhost:8000/ready      # ready again?
```

✅ Expect: with the DB off, `/health` is `[HTTP 200]` (the process is fine) and `/ready` is `[HTTP 503]`
(it can't reach the DB). After `start db`, `/ready` is `[HTTP 200]` again.

## Step 1.13: Tests

```bash
docker compose run --rm tests                                  # all tests: unit + integration (uses its own test DB)
docker run --rm taskapi:test pytest -m "not integration" -q    # only unit tests, no database needed
docker compose rm -sf test-db                                  # remove ONLY the test database afterwards
```

✅ Expect: `8 passed` for all tests, and `5 passed, 3 deselected` for unit only. Nothing says `failed`.

## Step 1.14: Does the data survive a restart?

```bash
curl -s -X POST localhost:8000/tasks -H "Content-Type: application/json" -d '{"title":"I should survive a restart"}'   # save a task
docker compose down              # remove containers + network (volumes are NOT removed)
docker volume ls | grep db-data  # is the database volume still there?
docker compose up -d             # start everything again
curl -s localhost:8000/tasks     # is the task still in the list?
```

✅ Expect: `devops-lab_db-data` is still listed after `down`, and the task `I should survive a restart` is still
in `/tasks`.

---

## ⏹️ Stop: what each command removes

| Command | Containers | Data (volume `db-data`) |
|---|---|---|
| `docker compose stop` | stopped, kept | ✅ kept |
| `docker compose start` | started again | ✅ kept |
| `docker compose down` | removed | ✅ kept |
| `docker compose down -v` | removed | ❌ **deleted** (the database is gone) |

## 🧯 Quick fixes

| Problem | Command |
|---|---|
| API not healthy | `docker compose logs api --tail 30` (read the error) |
| `/ready` returns 503 | `docker compose ps db` (is the DB down?), then `docker compose start db` |
| Port 8000 already in use | Change the LEFT number in `ports:` of `compose.yaml` |
| Rebuild after a code change | `docker compose up -d --build api` |
| Start completely fresh (⚠️ deletes data) | `docker compose down -v && docker compose up -d --build` |
