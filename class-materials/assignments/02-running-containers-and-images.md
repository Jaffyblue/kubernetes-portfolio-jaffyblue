# Assignment 02 — Running Containers & Images Deep Dive

> 📚 **Covers:** Sessions 3 (Running Containers) + 4 (Images Deep Dive)
> ⏱ **Estimated time:** 90–120 minutes
> 👤 **Individual** | 🟢 **Beginner**
> 📝 **Submission:** Markdown report via Pull Request — reviewed by a TA

## Why this assignment exists

Sessions 3 and 4 are where Docker stops being abstract. By the end of them you should be able to **build an image** and **run a container from it correctly** — with a sensible port mapping, the right environment variables, resource limits, a restart policy, and a clear understanding of what's actually living inside the image.

This assignment forces you to do all of that on a single small app you write yourself. You'll build an image, run it three different ways, inspect its layers and digest, tag it for a registry, and report what you saw. Your TA will read the report and the linked artifacts to confirm you understood — not just executed — the steps.

---

## Learning objectives

By the end of this assignment you should be able to:

- Run a container in **foreground, detached, and interactive** modes and explain when to use each
- Use `docker run` flags fluently: `-d`, `--name`, `-p`, `-e`, `--rm`, `-it`, `--restart`, `--memory`, `--cpus`
- Walk through the **container lifecycle**: `create`, `start`, `stop`, `pause`, `kill`, `rm`
- Use `logs`, `exec`, `inspect`, and `stats` to understand a running container
- Write a working **Dockerfile** for a simple app and build it with `docker build`
- Read `docker image history` and explain what each layer came from
- Tell the difference between a **tag** and a **digest**, and explain why digests are safer in production
- Use `.dockerignore` to keep build context lean
- Tag and (optionally) push an image to a registry

---

## Prerequisites

- [ ] Assignment 01 submitted and merged (or feedback addressed)
- [ ] Lab 03 (`class-materials/labs/03-running-containers/`) completed
- [ ] Lab 04 (`class-materials/labs/04-images/`) completed
- [ ] A free [Docker Hub](https://hub.docker.com) **or** [GitHub](https://github.com) account if you want to push the image (optional — you can skip the push and still pass)
- [ ] You have forked the cohort repo and can open PRs against it

---

## Part 1 — Build your own image (30–40 min)

You'll write a minimal HTTP service, package it as a Docker image, and inspect what you produced.

### 1.1 Write the app

Create a working directory **outside** the cohort repo:

```bash
mkdir -p ~/assignment-02 && cd ~/assignment-02
```

Pick **one** language — Python or Node.js — and create the file below.

**Python (`app.py`):**

```python
import http.server, socketserver, os, datetime

PORT = int(os.environ.get("PORT", 8000))
GREETING = os.environ.get("GREETING", "hello")
NAME = os.environ.get("STUDENT_NAME", "anonymous")

class Handler(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        body = f"{GREETING}, {NAME} — {datetime.datetime.utcnow().isoformat()}Z\n"
        self.send_response(200)
        self.send_header("Content-Type", "text/plain")
        self.end_headers()
        self.wfile.write(body.encode())
    def log_message(self, fmt, *args):
        print(f"[req] {self.address_string()} {fmt % args}", flush=True)

with socketserver.TCPServer(("", PORT), Handler) as srv:
    print(f"listening on :{PORT}", flush=True)
    srv.serve_forever()
```

**Node.js (`app.js`):**

```js
const http = require('http');
const PORT = parseInt(process.env.PORT || '8000', 10);
const GREETING = process.env.GREETING || 'hello';
const NAME = process.env.STUDENT_NAME || 'anonymous';

http.createServer((req, res) => {
  const body = `${GREETING}, ${NAME} — ${new Date().toISOString()}\n`;
  res.writeHead(200, { 'Content-Type': 'text/plain' });
  res.end(body);
  console.log(`[req] ${req.socket.remoteAddress} ${req.method} ${req.url}`);
}).listen(PORT, () => console.log(`listening on :${PORT}`));
```

### 1.2 Write the Dockerfile

```dockerfile
# Pick the FROM that matches your language choice above.
# Python:
FROM python:3.11-slim
# Node:
# FROM node:20-alpine

WORKDIR /app
COPY app.py .
# For Node, use: COPY app.js .

ENV PORT=8000
EXPOSE 8000

# Python:
CMD ["python", "app.py"]
# Node:
# CMD ["node", "app.js"]
```

> **Required:** delete the lines for the language you didn't pick. Don't ship a Dockerfile with both stacks commented out.

### 1.3 Add `.dockerignore`

```
.git
.gitignore
node_modules
__pycache__
*.pyc
*.log
README.md
```

> **Question 1 (record the answer for your report):** what does `.dockerignore` actually affect? Why does excluding `.git` matter even though you didn't `COPY .git` anywhere?

### 1.4 Build and tag

```bash
docker image build -t cohort-greet:0.1.0 .
docker image ls cohort-greet
```

> **Question 2:** look at the `IMAGE ID` and `SIZE` columns. What is the image ID actually a hash of?

### 1.5 Inspect layers and history

```bash
docker image history cohort-greet:0.1.0
docker image inspect cohort-greet:0.1.0 | head -40
docker image inspect -f '{{.Id}}' cohort-greet:0.1.0          # the digest
docker image inspect -f '{{.RepoTags}}' cohort-greet:0.1.0     # the human-readable tags
```

> **Question 3:** map each row of `docker image history` output back to a line in your Dockerfile (or the base image). Which row was the largest? Why?

---

## Part 2 — Run the container three ways (20–30 min)

Run the image you just built in **all three** modes and capture what happens for each.

### 2.1 Foreground

```bash
docker container run --rm -p 8080:8000 -e STUDENT_NAME="<your name>" cohort-greet:0.1.0
```

In another terminal:

```bash
curl http://localhost:8080
```

Watch the request log appear in the first terminal. Stop with `Ctrl+C`.

### 2.2 Detached, named, with environment + restart policy + resource limits

```bash
docker container run -d \
  --name greet \
  -p 8080:8000 \
  -e STUDENT_NAME="<your name>" \
  -e GREETING="hi" \
  --restart unless-stopped \
  --memory 64m \
  --cpus 0.25 \
  cohort-greet:0.1.0

curl http://localhost:8080
docker container logs greet
docker container stats --no-stream greet
docker container inspect -f '{{.HostConfig.RestartPolicy.Name}}' greet
docker container inspect -f '{{.HostConfig.Memory}}' greet
```

> **Question 4:** the `--memory 64m` flag prints what value from `inspect`? Why is the unit different?

### 2.3 Interactive shell into the running container

```bash
docker container exec -it greet sh
# inside:
env | sort
ls /app
ps aux        # what PID is your app?
exit
```

> **Question 5:** what PID is your app process inside the container? What does that tell you about how the container was started?

### 2.4 Lifecycle drill

```bash
docker container pause greet
docker container ls            # status: Paused
curl --max-time 3 http://localhost:8080 || echo "no response while paused"

docker container unpause greet
curl http://localhost:8080

docker container stop greet    # graceful (SIGTERM, then SIGKILL after grace)
docker container ls -a

docker container start greet   # back from Exited
docker container kill greet    # immediate SIGKILL
docker container rm greet
```

> **Question 6:** what is the difference between `stop` and `kill`? Which one would you use for a database container, and why?

---

## Part 3 — Tags, digests, and registries (15–20 min)

### 3.1 Multiple tags for the same image

```bash
docker image tag cohort-greet:0.1.0 cohort-greet:latest
docker image tag cohort-greet:0.1.0 cohort-greet:0.1
docker image ls cohort-greet
```

> **Question 7:** the three rows have the same `IMAGE ID`. What does that prove about how Docker stores tags?

### 3.2 Pull by digest

Pull a public image both by tag and by digest, and observe the difference:

```bash
docker image pull alpine:3.19
docker image inspect alpine:3.19 -f '{{index .RepoDigests 0}}'

# Now pull using the digest you just got
DIGEST=$(docker image inspect alpine:3.19 -f '{{index .RepoDigests 0}}')
docker image pull "$DIGEST"
docker image ls --digests alpine
```

> **Question 8:** if Docker Hub re-tagged `alpine:3.19` tomorrow to point at a different layer set, would `alpine:3.19` and `alpine@sha256:...` (the digest) give you the same image? Explain in two sentences.

### 3.3 (Optional) Push to a registry

If you have a Docker Hub or GHCR account, push your image. **Skip this section if you don't — it's not required to pass.**

```bash
# Docker Hub example
REGISTRY=docker.io/<your-dockerhub-username>
docker image tag cohort-greet:0.1.0 $REGISTRY/cohort-greet:0.1.0
docker login
docker image push $REGISTRY/cohort-greet:0.1.0
```

Capture the registry URL of your pushed image for the report.

### 3.4 Clean up

```bash
docker container rm -f greet 2>/dev/null
docker image rm cohort-greet:latest cohort-greet:0.1 cohort-greet:0.1.0 2>/dev/null
docker system df
```

---

## Part 4 — The report (15–20 min)

Write a markdown file named **`assignment-02-<your-github-username>.md`** containing the sections below. Keep it focused — TAs read a lot of these, and clarity beats length.

```markdown
# Assignment 02 — <Your Name>

**GitHub username:** <your-username>
**Date completed:** YYYY-MM-DD
**Language chosen:** Python | Node.js

## 1. The image I built

- Final image ID: `<docker image inspect -f '{{.Id}}' cohort-greet:0.1.0>`
- Image size: `<from docker image ls>`
- Number of layers: `<from docker image history | wc -l minus 1 for header>`

### Dockerfile
\`\`\`dockerfile
<paste your final Dockerfile here>
\`\`\`

### .dockerignore
\`\`\`
<paste your .dockerignore here>
\`\`\`

## 2. Answers to the 8 questions

**Q1 — what `.dockerignore` affects:** ...
**Q2 — what is the image ID a hash of:** ...
**Q3 — largest layer and why:** ...
**Q4 — `--memory 64m` shows up as what value:** ...
**Q5 — PID of my app inside the container:** ...
**Q6 — `stop` vs `kill`, and which for a database:** ...
**Q7 — what same-IMAGE-ID-across-tags proves:** ...
**Q8 — tag vs digest mutability:** ...

## 3. Evidence

Paste the **command + output** for each of these. Use fenced code blocks. Trim long output to the relevant lines.

- `docker image history cohort-greet:0.1.0`
- `docker container run` (Part 2.2 — the detached run with all flags)
- `docker container logs greet` after 2 curl requests
- `docker container stats --no-stream greet`
- `docker container inspect -f '{{.HostConfig.RestartPolicy.Name}} {{.HostConfig.Memory}}' greet`
- `docker image ls cohort-greet` (showing the three tags from Part 3.1)
- (Optional) URL of your pushed image on Docker Hub / GHCR

## 4. One thing that surprised me

(2–4 sentences. Be specific — "the image was bigger than I expected because the Python base image alone is 130MB and my app is ~2KB" is a good answer; "Docker is cool" is not.)

## 5. One thing I'm still unsure about

(One sentence. This is what your TA will follow up on in office hours.)
```

---

## Submission — Pull Request workflow

> Read this section carefully. PRs that don't follow it will be sent back without review.

### Step 1 — Fork the cohort repo (if you haven't already)

Click **Fork** on `https://github.com/emage-tech/kubernetes-january-2026-cohort` and clone your fork locally.

### Step 2 — Create a branch off `main`

Branch name format: `feat/assignment-02-<your-github-username>`

```bash
git checkout main
git pull origin main
git checkout -b feat/assignment-02-<your-github-username>
```

### Step 3 — Add your report

Save your report at:

```
submissions/assignment-02/<your-github-username>.md
```

If `submissions/assignment-02/` doesn't exist yet, create it. **Do not edit any other files** — your PR should be a single new file.

### Step 4 — Commit using Conventional Commits

```bash
git add submissions/assignment-02/<your-github-username>.md
git commit -m "feat(assignment-02): submit report for <your-github-username>"
git push origin feat/assignment-02-<your-github-username>
```

### Step 5 — Open the PR

Open a PR from your fork's branch into the cohort repo's `main`. Use this PR title and body:

**Title:**
```
feat(assignment-02): submit report for <your-github-username>
```

**Body:**
```markdown
## Assignment 02 submission

- **Student:** <Your Name>
- **GitHub username:** <your-username>
- **Cohort:** Kubernetes January 2026
- **Sessions covered:** 3 (Running Containers) + 4 (Images Deep Dive)

## Checklist
- [ ] My report lives at `submissions/assignment-02/<my-username>.md`
- [ ] My PR changes exactly one file
- [ ] I answered all 8 questions
- [ ] I included the requested command outputs as evidence
- [ ] I cleaned up containers and images on my machine
- [ ] I read CONTRIBUTING.md and followed the branch + commit conventions

## Time spent
~<N> hours
```

### Step 6 — Request a TA review

Tag a TA in the PR (`@<ta-handle>`) or post the PR link in the cohort `#assignments` Slack channel. **Do not merge yourself** — the TA will merge after approval.

---

## TA review rubric

> Students: read this so you know what your TA is looking for. TAs: this is the rubric — please leave one comment per failing line, and approve only when all are green.

| # | Criterion | Pass condition |
|---|-----------|---------------|
| 1 | **PR hygiene** | One file changed, correct path, branch name follows convention, commit message is Conventional Commits |
| 2 | **Dockerfile correctness** | Builds successfully if cloned and run; uses one language stack, not both; has `WORKDIR`, `COPY`, `EXPOSE`, `CMD`; doesn't `COPY .` blindly |
| 3 | **`.dockerignore` present** | File exists and excludes at least `.git` and language-specific cache dirs |
| 4 | **All 8 questions answered** | Each answer is specific and demonstrates understanding — not just paraphrased questions |
| 5 | **Evidence is real** | Command output looks like actual output from their machine, not invented; image IDs are valid sha256 prefixes |
| 6 | **Lifecycle understood** | Q6 (`stop` vs `kill`) clearly distinguishes graceful SIGTERM vs SIGKILL and gives a sensible answer for the database case |
| 7 | **Tags vs digests understood** | Q7 + Q8 show that the student knows tags are mutable pointers and digests are immutable content hashes |
| 8 | **Surprise + uncertainty are concrete** | Section 4 names a specific observation; Section 5 names a specific question, not "I want to learn more about Docker" |

**Approve when:** 7 of 8 criteria pass.
**Request changes when:** ≥2 criteria fail, or any criterion that touches understanding (4, 6, 7) fails.
**Office-hours follow-up:** every Section 5 should end up in the next office-hours queue. TAs, please copy-paste them into the office-hours doc when you merge.

---

## Common pitfalls

**Build fails with "no such file or directory: app.py"** — you ran `docker build` from the wrong directory. The `COPY app.py .` instruction looks in the build context (the path you passed to `docker build`), not your current directory.

**`curl: (52) Empty reply from server`** — your app inside the container is listening on `127.0.0.1` instead of `0.0.0.0`. Containers can't reach `127.0.0.1` from outside. Bind to `0.0.0.0`.

**`docker container stats greet` shows nothing** — the container exited. Check `docker container ls -a` and look at the logs.

**`--memory 64m` ignored on Docker Desktop (macOS/Windows)** — make sure Docker Desktop has memory headroom in Settings → Resources. The host has to actually have the memory to enforce limits.

**Pushed image rejected with "denied: requested access to the resource is denied"** — you didn't `docker login`, or your tag doesn't include your username (`docker.io/<you>/cohort-greet:0.1.0`).

---

## Going further (optional, ungraded)

1. Convert your Dockerfile into a **multi-stage build**. For Python this is harder (interpreted) — try a Go or Java rewrite instead, and report the size difference.
2. Add a `HEALTHCHECK` instruction and watch `docker container ls` show `(healthy)` / `(unhealthy)`.
3. Run your image as a **non-root user** (`USER 1000:1000` after creating the user). What breaks? What had to change?
4. Pull your pushed image on a friend's machine (or a fresh VM) and confirm it runs identically.

---

## What's next

- **Lab 05** — Dockerfile best practices, multi-stage, BuildKit
- **Session 5** — Dockerfile Best Practices & Advanced Builds
- **Assignment 03** — Sessions 5 + 6 (Dockerfile best practices + Docker networking)
