Assignment 03 — Jafaru Egieya
**GitHub username: jaffyblue
**Date completed: 2026-05-18
**Git SHA of submitted app:sha256:f9fb4061426909759b223abab7beec075f6cd01bf3ae2b3540156e601828b401

## 1. Size comparison table

| Variant              | Size   | Layers | Stop time | Exit code   |
|----------------------|--------|--------|-----------|-------------|
| `cohort-greet:naive` | 1.6 GB |   19   |  5.378s   | 137         |
| `cohort-greet:multi` | 233 MB |   12   |  0.30s    | 3           |

(Layers = output of `docker image history <tag> | wc -l` minus 1 for the header.)

## 2. Final image digest

`sha256:sha256:f9fb4061426909759b223abab7beec075f6cd01bf3ae2b3540156e601828b401`

## 3. Answers to the 7 questions

**Q1 — naive size + stop behaviour + why:** ...
The naïve size is about 1.6 GB
The behavior occurs because CMD gunicorn -b 0.0.0.0:8080 app:app uses the shell form, while CMD ["gunicorn", "-b", "0.0.0.0:8080", "app:app"] is the exec form. In shell form, Docker starts /bin/sh -c as PID 1, and that shell then launches Gunicorn as a child process. In exec form, Gunicorn runs directly as PID 1, without the extra shell layer. The exec form is generally better because signal handling is cleaner, argument passing is more predictable, and container shutdown is more graceful. 


jaffym@CI529360:~/assignment-03$ docker image ls --format 'table {{.Repository}}\t{{.Tag}}\t{{.Size}}' | grep cohort-greet
cohort-greet                		multi     233MB
cohort-greet                		naive     1.62GB
jaffym/cohort-greet             	0.1.0      186MB

**Q2 — build output, CACHED vs rebuilt:** ...
During the rebuild, all listed layers were cached: #7, #8, #9, #10, #11, #12, and #13. Even the RUN pip install --no-cache-dir -r requirements.txt step was cached, as shown by #11 CACHED.
In the earlier build, those steps were executed rather than reused from cache. The log shows RUN python -m venv /opt/venv, WORKDIR /app, COPY requirements.txt ., RUN pip install --no-cache-dir -r requirements.txt, COPY --from=build /opt/venv /opt/venv, RUN useradd --uid 1000 --create-home app, and COPY --chown=app:app app.py . being built normally.
They were cached on the rebuild because the Dockerfile instructions, base image, and copied inputs such as requirements.txt and app.py had not changed, so Docker reused the previously built layers instead of rebuilding them. pip install was also cached because the requirements.txt layer did not change.


**Q3 — new stop time/exit + which change:** ...
Compared to Question 1, the new stop time was about 0.3 seconds and the new exit code was 3. This is an improvement over the earlier stop time of about 5 seconds and exit code 137.
The Dockerfile change responsible was switching the container start command to the exec form:
CMD ["gunicorn", "-b", "0.0.0.0:8080", "app:app"]
instead of the shell form.
This improved shutdown behavior because Gunicorn now runs directly as PID 1 rather than being started through an extra shell process. As a result, signals are delivered more directly to the application, so the container stops faster and more cleanly. The reduced stop time and change in exit code show that signal handling became more graceful.

**Q4 — size reduction breakdown:** ...
 jaffym@CI529360:~/assignment-03$ docker image ls cohort-greet:naive                                                                                                                                                                                                               
IMAGE                ID             DISK USAGE   CONTENT SIZE   EXTRA
cohort-greet:naive   f9fb40614269       1.62GB          416MB

jaffym@CI529360:~/assignment-03$ docker image ls cohort-greet:multi                                                                                                                                                                                                          
IMAGE                ID             DISK USAGE   CONTENT SIZE   EXTRA
cohort-greet:multi   11abba977a3a        233MB         55.3MB

cohort-greet:naive has a content size of 416 MB, while cohort-greet:multi is 55.3 MB. This means the multi-stage image shrank by about 86.7%.
The biggest savings came from leaving build-only content behind in the build stage. In the naïve image, layers like:
•	FROM python:3.11 
•	COPY . . 
•	RUN pip install -r requirements.txt 
stayed in the final image along with the full build context and a heavier base image.
In the multi-stage image, the final runtime stage only keeps the layers needed to run the app, such as:
•	FROM python:3.11-slim 
•	COPY --from=build /opt/venv /opt/venv 
•	COPY --chown=app:app app.py . 
Using python:3.11-slim instead of python:3.11 also saved substantial space. The --no-cache-dir option helped reduce leftover pip cache files, but the largest reduction came from the slimmer base image and not carrying the full build stage into the runtime image.

**Q5 — cache-mount timings + CI relevance:** ...
jaffym@CI529360:~/assignment-03$ { time docker image build --no-cache -t cohort-greet:multi . ; } 2>&1 | tail -2
user    0m0.160s
sys     0m0.234s

jaffym@CI529360:~/assignment-03$ { time docker image build --no-cache -t cohort-greet:multi . ; } 2>&1 | tail -2
user    0m0.131s
sys     0m0.156s

Comparing the two wall-clock times, the second build saved 18% for the user and 33.33% for the system. In a CI pipeline, this matters when the layer cache is cold but dependency downloads or package-install steps can still be reused through a persisted remote cache. The biggest benefit is for expensive steps like pip install, because even if the image layers are rebuilt, cached dependencies can reduce network downloads and rebuild time.

**Q6 — secret marker + what `ARG` would leak:** ...
docker container run --rm cohort-greet:secret cat /where-token-was-used
5419
docker image history --no-trunc cohort-greet:secret | grep -i "$PYPI_TOKEN" && echo "LEAKED" || echo "no leak"
no leak
The file /where-token-was-used proves the build could read the secret, because it contains the first 4 characters of the token. The no leak result shows the full token was not stored in the final image history. If ARG PYPI_TOKEN had been used instead, the token could have been exposed in the image metadata or build history, making it recoverable by someone inspecting the image.

**Q7 — tag vs digest for k8s manifest:** ...
For a production Kubernetes manifest, I would put the image digest in the image: field, for example cohort-greet@sha256:..., because a digest points to one exact image content. A tag such as 0.1.0, git-c99f41e, or latest can be moved later to point to a different image, so it is not fully reliable for production deployment.
If the security team mandates exact reproducibility, then digest pinning becomes even more important because it guarantees that every deployment pulls the exact same image bytes every time. In that case, I might still keep a semver or git-SHA tag for human readability and traceability, but the actual Kubernetes image: field should use the digest.

## 4. Files

### Final `Dockerfile`
\`\`\`dockerfile
FROM python:3.11-slim AS build
RUN python -m venv /opt/venv
ENV PATH=/opt/venv/bin:$PATH
WORKDIR /app
COPY requirements.txt .
RUN --mount=type=cache,target=/root/.cache/pip \
    pip install --no-cache-dir -r requirements.txt

FROM python:3.11-slim AS runtime
COPY --from=build /opt/venv /opt/venv
ENV PATH=/opt/venv/bin:$PATH
WORKDIR /app

RUN useradd --uid 1000 --create-home app
COPY --chown=app:app app.py .
EXPOSE 8080

HEALTHCHECK --interval=30s --timeout=3s --start-period=5s --retries=3 \
  CMD ["python", "-c", "import urllib.request,sys; \
try: sys.exit(0 if urllib.request.urlopen('http://127.0.0.1:8080/healthz').status == 200 else 1) \
except: sys.exit(1)"]

USER app

CMD ["gunicorn", "b", "0.0.0.0:8080", "app:app"]
\`\`\`

### `Dockerfile.naive`
\`\`\`dockerfile
FROM python:3.11
WORKDIR /app
COPY . .
RUN pip install -r requirements.txt
EXPOSE 8080
CMD gunicorn -b 0.0.0.0:8080 app:app
\`\`\`

### `Dockerfile.secret`
\`\`\`dockerfile
FROM python:3.11-slim
RUN --mount=type=secret,id=pypi_token \
    sh -c 'head -c 4 /run/secrets/pypi_token > /where-token-was-used'
\`\`\`

### `.dockerignore`
\`\`\`
.git/
.gitignore
__pycache__/
*.pyc
Dockerfile*
*.md
.env*
\`\`\`

## 5. Evidence
For each, paste the command and output. Trim long output to the relevant lines.

- `docker image ls cohort-greet`
REPOSITORY     		TAG             		IMAGE ID
cohort-greet   		secret          		88cb1229311f
cohort-greet   		0.1.0           		06f9aa7aaa28
cohort-greet   		0.1.0-c99f41e           	06f9aa7aaa28
cohort-greet   		git-c99f41e       	        06f9aa7aaa28
cohort-greet   		multi           		06f9aa7aaa28
cohort-greet   		naive           		f9fb40614269

- `docker image history cohort-greet:multi` (truncate long base-image rows)

- `docker container run --rm cohort-greet:secret cat /where-token-was-used`
5419
- The "no leak" / "LEAKED" check from Part 3.2
docker image history --no-trunc cohort-greet:secret | grep -i "$PYPI_TOKEN" && echo "LEAKED" || echo "no leak"
no leak

- `docker container run --rm hadolint/hadolint < Dockerfile` (should be empty)
empty

- The two timing lines from Part 3.1 (cold vs warm cache mount)
jaffym@CI529360:~/assignment-03$ { time docker image build --no-cache -t cohort-greet:multi . ; } 2>&1 | tail -2
user    0m0.160s
sys     0m0.234s

jaffym@CI529360:~/assignment-03$ { time docker image build --no-cache -t cohort-greet:multi . ; } 2>&1 | tail -2
user    0m0.131s
sys     0m0.156s

https://hub.docker.com/repository/docker/jaffym/cohort-greet/general

## 6. One trade-off I had to make
(2–4 sentences. Pick **one** decision where the slides offered multiple options and you had to choose: alpine vs slim vs distroless, USER 1000 vs `useradd app`, healthcheck via python vs installing curl, etc. Explain why you chose what you chose and what you'd give up by picking the other.)
I chose a smaller base image because it reduces image size, which lowers storage, transfer time, and resources overhead during deployment. The container can still run effectively without carrying unnecessary packages. The tradeoff is that a smaller image may be less convenient for debugging or troubleshooting because fewer tools are preinstalled. Also, a smaller size has significantly lowers the attack surface of bad actors. 

## 7. One thing I'm still unsure about
One thing I still need clarity on is the use HEALTHCHECK instead of curl in the Dockerfile





