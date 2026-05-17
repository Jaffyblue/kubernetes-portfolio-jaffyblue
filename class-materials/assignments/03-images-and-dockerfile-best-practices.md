# Assignment 03 — Images & Dockerfile Best Practices

> 📬 **Before you start:** Read the [Submission Guide](./SUBMISSION-GUIDE.md) for how to structure and submit your work.
> 📖 **Reference submission:** See [assignment-01-reference.md](https://github.com/emage-tech/kubernetes-january-2026-cohort/blob/main/submissions/assignment-01/assignment-01-reference.md) for a model of the depth + format TAs expect.
>
> 📚 **Covers:** Sessions 4 (Images Deep Dive) + 5 (Dockerfile Best Practices & Advanced Builds)
> ⏱ **Estimated time:** 120–180 minutes
> 👤 **Individual** | 🟡 **Intermediate**
> 📝 **Submission:** Single markdown report (Dockerfiles pasted inline) pushed to your own public repo — reviewed by a TA

## Why this assignment exists

Assignment 02 had you build *any* image that runs. This one is about building one that you'd be willing to put your name on in code review. A real Dockerfile is judged on **size**, **layer caching behaviour**, **security posture**, **build reproducibility**, and **signal handling** — and each of those has a wrong default that bites in production.

You'll take a small Flask app, write it three times — naive, multi-stage, then multi-stage with BuildKit features — and measure the difference at every step. Then you'll lint it, pin it, and document what changed and why. Your TA isn't grading whether it builds; they're grading whether you can **explain the trade-offs** between each version.

---

## Learning objectives

By the end of this assignment you should be able to:

- Write a **multi-stage** Dockerfile that strips the build toolchain out of the runtime image
- Order instructions so that **layer caching** works — measure cache hit / miss
- Use **BuildKit cache mounts** to make dependency installs survive a cold layer cache
- Use **BuildKit secret mounts** to inject a build-time secret without leaking it to a layer
- Pick a sensible **base image** for the workload and justify the choice
- Run the container as a **non-root user** without breaking the app
- Pick between **shell form** and **exec form** for `CMD` / `ENTRYPOINT` based on signal-handling requirements
- Add a working **HEALTHCHECK** that doesn't assume tools that aren't in the base image
- **Lint** a Dockerfile with `hadolint` and resolve the warnings
- Tag an image with **semver, git SHA, and a digest pin** — and explain when to use each
- Read `docker image history`, `docker image inspect`, and `docker buildx imagetools inspect` output

---

## Prerequisites

- [ ] Assignment 02 submitted and merged (or feedback addressed)
- [ ] Lab 04 (`class-materials/labs/04-images/`) completed
- [ ] Lab 05 (`class-materials/labs/05-dockerfiles/`) completed
- [ ] Docker 23+ with BuildKit enabled (the default)
- [ ] You have a working `~/.gitconfig` so `git rev-parse --short HEAD` returns a real SHA
- [ ] You have your own **public** GitHub repo set up per the [Submission Guide](./SUBMISSION-GUIDE.md)
- [ ] (Optional, for Part 5) A GHCR or Docker Hub account if you want to push

---

## The app you'll be packaging

You'll keep the **same app** through all four versions of the Dockerfile so the differences you measure are about the Dockerfile alone.

Create a working directory **outside** the cohort repo and run `git init` in it so you'll have a real git SHA to tag with:

```bash
mkdir -p ~/assignment-03 && cd ~/assignment-03
git init -q && git commit --allow-empty -m "init" -q
```

**`app.py`**

```python
import os, signal, sys
from flask import Flask

app = Flask(__name__)


@app.get("/")
def hello():
    return f"hello from {os.environ.get('STUDENT_NAME', 'anonymous')}\n"


@app.get("/healthz")
def healthz():
    return ("ok", 200)


def shutdown(*_):
    print("shutting down gracefully", flush=True)
    sys.exit(0)


signal.signal(signal.SIGTERM, shutdown)
```

**`requirements.txt`**

```text
flask==3.0.3
gunicorn==22.0.0
```

Commit these two files so you have a clean starting SHA:

```bash
git add app.py requirements.txt && git commit -q -m "app: initial flask service"
```

> The SIGTERM handler in `app.py` is what makes Part 4.3 work. Don't remove it.

---

## Part 1 — Naive Dockerfile, baseline measurements (20–30 min)

Write the **worst reasonable** Dockerfile — the one a new engineer would write on day one. It must work, but it doesn't have to be good.

### 1.1 Write `Dockerfile.naive`

```dockerfile
FROM python:3.11
WORKDIR /app
COPY . .
RUN pip install -r requirements.txt
EXPOSE 8080
CMD gunicorn -b 0.0.0.0:8080 app:app
```

### 1.2 Build, run, and measure

```bash
docker image build -f Dockerfile.naive -t cohort-greet:naive .
docker image ls cohort-greet:naive --format 'naive  | {{.Size}}'
docker image history cohort-greet:naive | head -15

docker container run --rm -d -p 18080:8080 --name greet-naive cohort-greet:naive
sleep 1 && curl -sf http://localhost:18080
docker container rm -f greet-naive
```

### 1.3 Record the SIGTERM behaviour

Now measure how cleanly the container shuts down — this number gets used later.

```bash
docker container run -d --name greet-naive cohort-greet:naive
sleep 1
{ time docker container stop --timeout 5 greet-naive ; } 2>&1 | grep real
docker container inspect greet-naive --format 'ExitCode={{.State.ExitCode}}'
docker container rm greet-naive
```

> **Question 1 (record for the report):** what was the **size** of `cohort-greet:naive`?  What was the **stop time** and **exit code**? Look at the `CMD` line in your Dockerfile — explain why the exit code is what it is. (Hint: read the "Shell Form vs Exec Form" section of the Session 5 slides.)

---

## Part 2 — Multi-stage Dockerfile with proper layer ordering (30–40 min)

Now write the version you'd put up for review. It must:

- Use **multi-stage** — a build stage that compiles dependencies, and a runtime stage that doesn't carry build tools
- Use **`/opt/venv`**, not `pip install --user`, so a non-root runtime user can read the installed packages
- Put `COPY requirements.txt` **before** `COPY app.py` so an app-code edit doesn't bust the install layer
- Use the **exec form** of `CMD` so SIGTERM reaches the Python process
- Run as a **non-root user** (`useradd … --uid 1000` and `USER app`)
- Have a working **HEALTHCHECK** that doesn't shell out to `curl` (it's not in `python:3.11-slim`)

### 2.1 Write `Dockerfile`

Start from this skeleton and complete it — don't just copy the slides verbatim, you'll be asked to justify your choices in Q3 and Q4.

```dockerfile
# syntax=docker/dockerfile:1.7

# ── build stage ──
FROM python:3.11-slim AS build
RUN python -m venv /opt/venv
ENV PATH=/opt/venv/bin:$PATH
WORKDIR /app
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

# ── runtime stage ──
FROM python:3.11-slim AS runtime
COPY --from=build /opt/venv /opt/venv
ENV PATH=/opt/venv/bin:$PATH
WORKDIR /app

# TODO: create a non-root user and chown /app

COPY app.py .
EXPOSE 8080

# TODO: add a HEALTHCHECK that uses python (not curl) to hit /healthz

# TODO: USER ... (non-root)

# TODO: CMD in exec form, gunicorn binding 0.0.0.0:8080
```

### 2.2 Write `.dockerignore`

Same syntax as `.gitignore`. At minimum exclude:

- `.git/`, `.gitignore`
- `__pycache__/`, `*.pyc`
- `Dockerfile*`, `*.md`
- `.env*`

### 2.3 Build and re-measure

```bash
docker image build -t cohort-greet:multi .
docker image ls --format 'table {{.Repository}}\t{{.Tag}}\t{{.Size}}' | grep cohort-greet

docker container run --rm -d -p 18080:8080 --name greet-multi cohort-greet:multi
sleep 1 && curl -sf http://localhost:18080
docker container rm -f greet-multi
```

### 2.4 Demonstrate that caching works

Touch only `app.py` and rebuild. The `pip install` layer should be a **cache hit**.

```bash
echo "# trivial edit $(date)" >> app.py
docker image build -t cohort-greet:multi . 2>&1 | grep -E "CACHED|RUN pip"
git checkout -- app.py    # revert the edit
```

> **Question 2:** paste the build output from the rebuild. Which layers were `CACHED`? Which was rebuilt? Why?

### 2.5 Confirm SIGTERM works now

```bash
docker container run -d --name greet-multi cohort-greet:multi
sleep 1
{ time docker container stop --timeout 5 greet-multi ; } 2>&1 | grep real
docker container inspect greet-multi --format 'ExitCode={{.State.ExitCode}}'
docker container rm greet-multi
```

> **Question 3:** compare to Q1. What is the **new stop time** and **new exit code**? Which Dockerfile change is responsible for the improvement, and *why*?

> **Question 4:** compare `docker image ls cohort-greet:naive` and `docker image ls cohort-greet:multi`. By what percentage did the image shrink? Walk through which Dockerfile decisions account for the savings. Be specific — name the layers.

---

## Part 3 — BuildKit features: cache mount + secret mount (20–30 min)

Take your `Dockerfile` from Part 2 and add two BuildKit features.

### 3.1 Add a pip cache mount

In the build stage, change the `RUN pip install …` line to mount a persistent cache:

```dockerfile
RUN --mount=type=cache,target=/root/.cache/pip \
    pip install --no-cache-dir -r requirements.txt
```

Now do a cold build to prove the cache actually helps. **First** wipe the BuildKit cache so the comparison is honest:

```bash
docker builder prune -af

# Cold build: cache mount empty
{ time docker image build --no-cache -t cohort-greet:multi . ; } 2>&1 | tail -2

# Cold layer cache, warm cache mount
{ time docker image build --no-cache -t cohort-greet:multi . ; } 2>&1 | tail -2
```

> **Question 5:** report both wall-clock times. How much did the second build save?  In a CI pipeline, where the layer cache is often cold but a remote cache mount can be persisted, when does this matter?

### 3.2 Use a build-time secret

Imagine `pip install` needed to authenticate against a private mirror. **Don't** put the token in an `ARG` (it would land in `docker history`). Use a secret mount.

Create `Dockerfile.secret` that simulates a private-mirror install. It should:

- Use `--mount=type=secret,id=pypi_token`
- Read the token at `/run/secrets/pypi_token`
- Write a marker file `/where-token-was-used` containing **only the first 4 characters** of the token (proof it was readable) — never the full token

Then:

```bash
export PYPI_TOKEN=$(openssl rand -hex 16)
docker image build --secret id=pypi_token,env=PYPI_TOKEN \
  -f Dockerfile.secret -t cohort-greet:secret .

docker container run --rm cohort-greet:secret cat /where-token-was-used
docker image history --no-trunc cohort-greet:secret | grep -i "$PYPI_TOKEN" \
  && echo "LEAKED" || echo "no leak"
```

> **Question 6:** paste the `/where-token-was-used` output **and** the "no leak" / "LEAKED" line. Then in 2–3 sentences explain *what would have leaked* if you'd used `ARG PYPI_TOKEN` instead of a secret mount.

---

## Part 4 — Lint, tag, and pin (20–30 min)

### 4.1 Lint with hadolint

```bash
docker container run --rm -i hadolint/hadolint < Dockerfile
```

If you see warnings, **fix them**. Common ones in this assignment:

- `DL3007` — pin the base image to a specific minor version (e.g. `python:3.11.10-slim` instead of `python:3.11-slim`)
- `DL3008` — pin apt package versions if you install any
- `DL3013` — pin pip package versions (you already did this in `requirements.txt`, but check)
- `DL3059` — collapse consecutive `RUN` instructions

Re-run hadolint until it's clean for **your `Dockerfile`** (your `Dockerfile.naive` and `Dockerfile.secret` don't have to be clean).

### 4.2 Tag with semver + git SHA + digest

```bash
VERSION=0.1.0
SHA=$(git rev-parse --short HEAD)

docker image tag cohort-greet:multi cohort-greet:${VERSION}
docker image tag cohort-greet:multi cohort-greet:${VERSION}-${SHA}
docker image tag cohort-greet:multi cohort-greet:git-${SHA}

docker image ls cohort-greet --format 'table {{.Repository}}\t{{.Tag}}\t{{.ID}}'
```

All four tags should share one `IMAGE ID` — they're four pointers to the same content.

### 4.3 Capture the digest

```bash
docker image inspect cohort-greet:${VERSION} -f '{{.Id}}'
```

That `sha256:…` value is your image's content-address. Save it for the report.

> **Question 7:** semver, git SHA, and digest pin are three different identifiers for what is — at this moment — the same image. Imagine you're writing a production Kubernetes manifest. Which one would you put in the `image:` field, and why? What changes if your security team mandates *exact* reproducibility?

### 4.4 (Optional) Push to a registry

If you have a Docker Hub or GHCR account, push the digest-pinnable tag:

```bash
REGISTRY=ghcr.io/<your-username>   # or docker.io/<your-username>
docker image tag cohort-greet:${VERSION}-${SHA} $REGISTRY/cohort-greet:${VERSION}-${SHA}
docker login $REGISTRY   # GHCR uses a PAT with `write:packages`
docker image push $REGISTRY/cohort-greet:${VERSION}-${SHA}

# Verify by pulling the digest back
PUSHED_DIGEST=$(docker buildx imagetools inspect $REGISTRY/cohort-greet:${VERSION}-${SHA} \
  --format '{{.Manifest.Digest}}')
echo "Pushed digest: $PUSHED_DIGEST"
```

---

## Part 5 — Clean up

```bash
docker container ls -aq --filter name=greet | xargs -r docker container rm -f
docker image ls --format '{{.Repository}}:{{.Tag}}' | grep '^cohort-greet' | xargs -r docker image rm
docker builder prune -af
docker system df
```

---

## Part 6 — The report (20–30 min)

Write a single markdown file named **`assignment-03-<your-github-username>.md`** containing the sections below. Paste your `Dockerfile`, `Dockerfile.naive`, `Dockerfile.secret`, and `.dockerignore` **inline** under section 4 as fenced code blocks — the report is self-contained, no separate file uploads needed. (`app.py` and `requirements.txt` don't need pasting; they're identical for every student.)

```markdown
# Assignment 03 — <Your Name>

**GitHub username:** <your-username>
**Date completed:** YYYY-MM-DD
**Git SHA of submitted app:** <git rev-parse --short HEAD>

## 1. Size comparison table

| Variant            | Size  | Layers | Stop time | Exit code |
|--------------------|-------|--------|-----------|-----------|
| `cohort-greet:naive` | XXX MB | XX     | X.X s     | X         |
| `cohort-greet:multi` | XXX MB | XX     | X.X s     | X         |

(Layers = output of `docker image history <tag> | wc -l` minus 1 for the header.)

## 2. Final image digest

`sha256:<full digest from docker image inspect>`

## 3. Answers to the 7 questions

**Q1 — naive size + stop behaviour + why:** ...
**Q2 — build output, CACHED vs rebuilt:** ...
**Q3 — new stop time/exit + which change:** ...
**Q4 — size reduction breakdown:** ...
**Q5 — cache-mount timings + CI relevance:** ...
**Q6 — secret marker + what `ARG` would leak:** ...
**Q7 — tag vs digest for k8s manifest:** ...

## 4. Files

### Final `Dockerfile`
\`\`\`dockerfile
<paste>
\`\`\`

### `Dockerfile.naive`
\`\`\`dockerfile
<paste>
\`\`\`

### `Dockerfile.secret`
\`\`\`dockerfile
<paste>
\`\`\`

### `.dockerignore`
\`\`\`
<paste>
\`\`\`

## 5. Evidence

For each, paste the command and output. Trim long output to the relevant lines.

- `docker image ls cohort-greet` (all your tags from Part 4.2)
- `docker image history cohort-greet:multi` (truncate long base-image rows)
- `docker container run --rm cohort-greet:secret cat /where-token-was-used`
- The "no leak" / "LEAKED" check from Part 3.2
- `docker container run --rm hadolint/hadolint < Dockerfile` (should be empty)
- The two timing lines from Part 3.1 (cold vs warm cache mount)
- (Optional) URL of your pushed image

## 6. One trade-off I had to make

(2–4 sentences. Pick **one** decision where the slides offered multiple options and you had to choose: alpine vs slim vs distroless, USER 1000 vs `useradd app`, healthcheck via python vs installing curl, etc. Explain why you chose what you chose and what you'd give up by picking the other.)

## 7. One thing I'm still unsure about

(One sentence. Goes to office hours.)
```

---

## Submission

Submit from **your own public GitHub repo**, not via PR to the cohort repo. The full process — repo naming, file layout, who to ping for review — lives in the **[Submission Guide](./SUBMISSION-GUIDE.md)**. Read it once, follow it every assignment.

**Quick reference for this assignment:**

- **File path in your repo:** `submissions/assignment-03/assignment-03-<your-github-username>.md`
- **Contents:** the single markdown report from Part 6 above. Paste `Dockerfile`, `Dockerfile.naive`, `Dockerfile.secret`, and `.dockerignore` **inline** as fenced code blocks under section 4 — no need to commit them as separate files.
- **Before you ping a TA — self-check:**
  - [ ] Final `Dockerfile` passes `hadolint` with no warnings
  - [ ] Multi-stage image stops with `ExitCode=0` (not 137) within `--timeout 5`
  - [ ] All 7 questions answered with explanations, not one-liners
  - [ ] Image digest in the report matches the actual built image
  - [ ] Repo is **public**
- **After pushing:** DM a TA on Slack with your repo URL + direct link to the file, or post both in `#assignments`.

> 📖 Compare your work against the [reference submission](https://github.com/emage-tech/kubernetes-january-2026-cohort/blob/main/submissions/assignment-01/assignment-01-reference.md) before pinging a TA — it shows the depth and structure they're looking for.

---

## TA review rubric

| # | Criterion | Pass condition |
|---|-----------|---------------|
| 1 | **Submission hygiene** | File lives at `submissions/assignment-03/assignment-03-<username>.md` in the student's own public repo; repo is public; TA was pinged on Slack with repo URL + direct file link |
| 2 | **Multi-stage correctness** | Two `FROM` lines with `AS` labels; runtime stage doesn't carry `pip`/build tools; venv at `/opt/venv` (not `/root/.local`) |
| 3 | **Layer ordering** | `COPY requirements.txt` + `pip install` happens **before** `COPY app.py`; Q2 shows the install layer was `CACHED` after touching only `app.py` |
| 4 | **Non-root + signals** | Runtime stage has a non-root `USER`; `CMD` is in **exec form**; Part 2.5 shows `ExitCode=0` within timeout (not 137) |
| 5 | **Working HEALTHCHECK** | `HEALTHCHECK` exists and uses a tool actually present in the base image (python urllib, not curl on `python:3.11-slim`) |
| 6 | **BuildKit features used correctly** | Cache mount on pip install; secret mount with a marker file proving readability but not leaking the token; "no leak" line shows up in evidence |
| 7 | **hadolint clean** | Final `Dockerfile` passes hadolint (Dockerfile.naive and Dockerfile.secret are not required to be clean) |
| 8 | **Tags + digest** | At least four tags share one image ID; the digest in the report matches the actual image; Q7 chooses digest pin (or `:VERSION-SHA`) for k8s and justifies it |
| 9 | **Size comparison + trade-off** | Section 1 table is filled in with real numbers; Section 6 names a specific trade-off (not "I wanted it smaller") |

**Approve when:** 8 of 9 criteria pass.
**Request changes when:** ≥2 criteria fail, or any of #2, #3, #4 fail (they are the load-bearing concepts).
**Office-hours follow-up:** every Section 7 should land in the next office-hours queue.

---

## Common pitfalls

**`pip install` runs on every build even though `requirements.txt` didn't change** — you `COPY . .` before `COPY requirements.txt`. Order matters; restructure.

**Container exits with code 137 (SIGKILL) after `docker stop`** — you used shell-form `CMD` (`CMD gunicorn …` not `CMD ["gunicorn", …]`), OR your app didn't install a SIGTERM handler. Both must be right.

**`Permission denied` on `/opt/venv/bin/gunicorn`** — you copied the venv but switched to `USER app` before fixing ownership of files the user needs to read. Make sure `/opt/venv` is world-readable (it is by default; this only breaks if you used `/root/.local` instead).

**`HEALTHCHECK` always shows `(unhealthy)`** — your base image doesn't have `curl`. Switch the probe to `python -c "import urllib.request; urllib.request.urlopen('http://localhost:8080/healthz')"` or install curl.

**`docker buildx imagetools inspect` fails** — you didn't push the image. The `imagetools` subcommand reads from the registry, not from your local cache.

**hadolint warning DL3007 fires on `python:3.11-slim`** — pin to a patch release (`python:3.11.10-slim`) or use the `# hadolint ignore=DL3007` escape hatch with a justifying comment.

---

## Going further (optional, ungraded)

1. **Multi-arch build.** Use `docker buildx` to produce `linux/amd64` + `linux/arm64` variants under one tag, push them, and inspect the resulting manifest list with `docker buildx imagetools inspect`. Report what you see and which manifest your local pull resolves to.
2. **Distroless runtime.** Swap the runtime stage to `gcr.io/distroless/python3-debian12`. Report what breaks (it will) and what had to change. Why is the venv approach particularly useful here?
3. **STOPSIGNAL tuning.** Some servers (nginx) listen for `SIGQUIT` for graceful shutdown, not `SIGTERM`. Add `STOPSIGNAL SIGQUIT` and demonstrate it works with a contrived script.
4. **Cache-to / cache-from for CI.** Use `--cache-to type=registry,ref=…` and `--cache-from` on a second machine (or a fresh `~/.docker/buildx` directory) and measure the cold-CI-runner speedup.

---

## What's next

- **Lab 06** — Docker networking
- **Session 6** — Docker Networking
- **Assignment 04** — Sessions 6 + 7 (Docker networking + volumes)
