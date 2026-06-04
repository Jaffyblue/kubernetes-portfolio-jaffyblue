# Assignment 04 — Jafaru Egieya
**Docker Networking & Volumes**  
**GitHub username:** jaffyblue  
**Date completed:** 2026-06-02

## Part 1 — Answers to the 11 questions

## Q1 — Default-bridge DNS gap

**Output**
```text
# Based on host file: '/etc/resolv.conf' (legacy)
# Overrides: []
--- dig db ---
--- getent ---
not found


dig db returned no records, and getent hosts db returned not found.
This happens because Docker does not provide automatic container-name DNS resolution on the default bridge the way it does on a user-defined bridge.
Docker's embedded DNS is mainly useful on user-defined bridge networks, where it serves container names and aliases; on the default bridge, those names are typically not published for DNS-based service discovery.

## Q2 - DB IP after restart + why hard-coding is wrong

No, the DB IP address did not change after restarting. The IP address stayed the same: *172.17.0.2*.
In production, hard-coding an IP and having no DNS are effectively the same bug because both make the application depend on an address that is not stable. Container IPs can change whenever a container is recreated, so a hard-coded IP is fragile.
Making this reliable on the default bridge would require manually managing static IPs or external name-resolution workarounds, which is error-prone; the better solution is to use a user-defined bridge and service names.


##Q3 — Subnet/gateway + flags to control them

Docker picked a subnet of 172.18.0.0/16 and a gateway of 172.18.0.1 for the cohort-net network.

If I wanted to control the subnet and gateway for the cohort-net network, I would use these flags:

--subnet
--gateway
--ip-range (optional but useful for controlling the container allocation range)

## Q4 — User-defined bridge DNS + design implication

**Command
docker container run --rm -it --network cohort-net nicolaka/netshoot \
  sh -c 'echo "--- dig db ---"; dig +short db; \
         echo "--- dig api ---"; dig +short api; \
         echo "--- curl api ---"; curl -sf http://api:8080/healthz && echo'

**Output**
--- dig db ---
172.18.0.2
--- dig api ---
172.18.0.3
--- curl api ---
ok

The difference between db on the default bridge and db on cohort-net is that cohort-net is a user-defined bridge network that provides Docker DNS.
Hence, db resolved to 172.18.0.2. A 10-service stack without service discovery does not scale well, because networking becomes manually coordinated instead of name-based and dynamic.


## Q5 — What isolated the stranger + how to bridge it

The isolation was provided by the Docker network primitive. Because db was not attached to the cohort-other user-defined network, Docker’s embedded DNS on that network did not publish the name db, so name resolution failed. To let it reach db while still running on cohort-other, I would connect the db container to cohort-other using:

```docker network connect cohort-other db


## Q6 — -p HOST:CONTAINER semantics

The third probe fails because 18080 is a host port mapping, not the API container’s port on the Docker network.
Containers on the same user-defined network reach each other through Docker networking and DNS, using the container name and the container’s internal port, which in this case is 8080.
So other containers should call http://api:8080/healthz, not http://api:18080/healthz.
The published port 18080 is mainly for access from the host, not for container-to-container communication.

`-p HOST:CONTAINER` does not modify the port the application uses inside the container.
The application still listens on the container port, while Docker installs NAT/DNAT rules on the host to forward traffic from the host port to the container’s IP and port. In this case, traffic to host port 18080 is forwarded to 172.18.0.3:8080.

## Q7 — docker rm -v vs named-volume behavior

`docker rm -fv` deleted the container, but the named volume cohort-db-data still remained. 
The -v flag on rm removes anonymous volumes associated with a container, but named volumes are not removed the same way unless explicitly deleted.

A named volume has a stable Docker-managed name and is easy to reconnect to replacement containers.
An anonymous volume is created without a meaningful name and is harder to refer to later.

## Q8 — Bind mount vs named volume + why not to poke the mountpoint

A bind mount can attach a specific existing host file or directory directly into a container, while a Docker-created volume cannot target an arbitrary host path in the same direct way.
A bind mount lets my container use my real source code, scripts, or configs live, while named volumes are better for persistent container data, not for directly editing host project files.

Two reasons to prefer named volumes for app data in production are:
They provide stable, reusable persistent storage that is easy to reattach to new containers.
They isolate application data from host-specific paths and reduce operational problems related to host directory structure and permissions.

Directly editing the volume Mountpoint is a bad idea because I can accidentally change permissions or ownership in ways the container does not expect. 
I could also accidentally corrupt app data, especially for databases. The host path exists, but it should be treated as an implementation detail rather than the normal way to manage application data.

## Q9 — When tmpfs is the right choice

One realistic workload where tmpfs is the right choice over a bind mount or named volume is runtime secrets, tokens, or scratch files. It provides two guarantees:

Data is memory-backed rather than disk-backed.
Data is automatically lost when the container stops, unlike bind mounts or volumes, which persist on disk.

## Q10 — Stopping DB before backup + production alternative

Stopping the database before backup prevents inconsistent live-file copies, such as partially written transactions or mismatched database files.
In other words, it helps avoid crash-consistency problems and logical corruption that can happen when a database is backed up while it is actively writing.

For a real Postgres workload, the production-grade alternative is an online backup strategy such as pg_basebackup together with WAL archiving and PITR. 
That allows backups without shutting the database down while still preserving transactional consistency and enabling point-in-time recovery.

# Q11 — Compose-managed network/volume + external: true

Docker Compose creates the same services, but with Compose-style names, for example api becomes api-1 and db becomes db-1.

With external: true, Compose treats the volume as outside its ownership, so it will not delete it during docker compose down -v. 
That can prevent a real outage by protecting critical persistent data from accidental teardown.



## Part 2 — Network + volume listing

- `docker network ls`

NETWORK ID     NAME          DRIVER    SCOPE
b60a8e6a2662   bridge        bridge    local
3c9d9ae8989d   cohort-net    bridge    local
82db35f0413b   host          host      local
49d55433e31c   none          null      local

- `docker network inspect cohort-net --format '{{json .IPAM.Config}}' | jq`

[
  {
    "Subnet": "172.18.0.0/16",
    "Gateway": "172.18.0.1"
  }
]

- `docker volume ls`

DRIVER    VOLUME NAME
local     25a92f8692e30125465b11848ca8f98e24cc4809b4f899a96b3ae8e0a9437e24
local     7109f178850fcef9c6d6df6a415d5a37b38c900e8641c629a6e457a8687ac879
local     cohort-db-data
local     python-docker-example_db-data

- `docker volume inspect cohort-db-data`

[
  {
    "CreatedAt": "2026-06-04T07:58:18-05:00",
    "Driver": "local",
    "Labels": null,
    "Mountpoint": "/var/lib/docker/volumes/cohort-db-data/_data",
    "Name": "cohort-db-data",
    "Options": null,
    "Scope": "local"
  }
]




## `Dockerfile` 

\`\`\`dockerfile 

FROM python:3.11-slim AS build
RUN python -m venv /opt/venv
ENV PATH=/opt/venv/bin:$PATH
WORKDIR /app
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

FROM python:3.11-slim AS runtime
RUN useradd --uid 1000 --create-home app
COPY --from=build /opt/venv /opt/venv
ENV PATH=/opt/venv/bin:$PATH
WORKDIR /app
COPY --chown=app:app app.py .
EXPOSE 8080
USER app
CMD ["gunicorn", "-b", "0.0.0.0:8080", "app:app"]

\`\`\`


## 'app.py`

\`\`\`python
import os, time
import psycopg2
from flask import Flask, request, jsonify

app = Flask(__name__)

DB_HOST = os.environ.get("DB_HOST", "db")
DB_USER = os.environ.get("DB_USER", "cohort")
DB_PASS = os.environ.get("DB_PASS", "cohort")
DB_NAME = os.environ.get("DB_NAME", "cohort")


def connect():
    for _ in range(30):
        try:
            return psycopg2.connect(
                host=DB_HOST, user=DB_USER, password=DB_PASS, dbname=DB_NAME
            )
        except psycopg2.OperationalError:
            time.sleep(1)
    raise RuntimeError("db never came up")


@app.before_request
def ensure_schema():
    if getattr(app, "_ready", False):
        return
    with connect() as c, c.cursor() as cur:
        cur.execute(
            "CREATE TABLE IF NOT EXISTS notes (id SERIAL PRIMARY KEY, body TEXT NOT NULL)"
        )
        c.commit()
    app._ready = True


@app.get("/notes")
def list_notes():
    with connect() as c, c.cursor() as cur:
        cur.execute("SELECT id, body FROM notes ORDER BY id")
        return jsonify([{"id": i, "body": b} for i, b in cur.fetchall()])


@app.post("/notes")
def add_note():
    body = request.json.get("body", "")
    with connect() as c, c.cursor() as cur:
        cur.execute("INSERT INTO notes (body) VALUES (%s) RETURNING id", (body,))
        c.commit()
        return jsonify({"id": cur.fetchone()[0], "body": body}), 201


@app.get("/healthz")
def healthz():
    return ("ok", 200)
\`\`\`



### 'compose.yml`
\`\`\`yaml
services:
  db:
    image: postgres:16-alpine
    environment:
      POSTGRES_USER: cohort
      POSTGRES_PASSWORD: cohort
      POSTGRES_DB: cohort
    volumes:
      - cohort-db-data:/var/lib/postgresql/data
    healthcheck:
      test: ["CMD-SHELL", "pg_isready -U cohort"]
      interval: 5s
      retries: 5
    networks:
      - cohort-net

  api:
    image: cohort-api:0.1.0
    environment:
      DB_HOST: db
    ports:
      - "18080:8080"
    depends_on:
      db:
        condition: service_healthy
    networks:
      - cohort-net

networks:
  cohort-net:

volumes:
  cohort-db-data:
    external: true
\`\`\`




## Part 4 — Evidence

# Part 1.2 — Netshoot DNS probe on the default bridge
# Based on host file: '/etc/resolv.conf' (legacy)
# Overrides: []
--- dig db ---
--- getent ---
not found

# Part 2.3 — Netshoot DNS probe on cohort-net
--- dig db ---
172.18.0.2
--- dig api ---
172.18.0.3
--- curl api ---
ok

# Part 2.5 — Stranger-container probe on cohort-other

Command

`docker container run --rm --network cohort-other nicolaka/netshoot \
  sh -c 'echo "--- ping db ---"; ping -c 2 -W 1 db 2>&1; \
         echo "--- dig db ---"; dig +short db'`

Output

--- ping db ---
ping: db: Name does not resolve
--- dig db ---
Part 3.1 — Three curls

Command

curl -sf http://localhost:18080/healthz && echo " (host -> 18080 OK)"

Output

ok (host -> 18080 OK)

Command

`docker container run --rm --network cohort-net nicolaka/netshoot \
  curl -sf http://api:8080/healthz && echo " (container -> 8080 OK)"`

Output

ok (container -> 8080 OK)

Command

`docker container run --rm --network cohort-net nicolaka/netshoot \
  curl -sf --max-time 3 http://api:18080/healthz \
  && echo " (port 18080 from container WORKED??)" \
  || echo " (port 18080 from container failed — as expected)"`

Output

(port 18080 from container failed — as expected)
Part 4.3 — docker volume ls after docker rm -fv throwaway-db

Command

`docker container rm -fv throwaway-db`

Output

`throwaway-db`

Command

`docker volume ls --filter name=cohort-db-data`

Output

DRIVER    VOLUME NAME
local     cohort-db-data



## Part 5.1 — Backup file exists

Command

`ls -lh cohort-db-data-*.tar.gz`

Output

-rw-r--r-- 1 root root 6.4M Jun  2 11:17 cohort-db-data-20260602.tar.gz

## Part 5.2 — Verification database restore

SELECT * FROM notes from the verification database showed the restored data as expected.


## Part 6 — Compose stack works

Command

`docker compose ps`

**Output

NAME                  IMAGE                COMMAND                  SERVICE   CREATED          STATUS                    PORTS
assignment-04-api-1   cohort-api:0.1.0     "gunicorn -b 0.0.0.0…"  api       13 seconds ago   Up 6 seconds              0.0.0.0:18080->8080/tcp, [::]:18080->8080/tcp
assignment-04-db-1    postgres:16-alpine   "docker-entrypoint.s…"  db        13 seconds ago   Up 12 seconds (healthy)   5432/tcp


**Command

curl -s http://localhost:18080/notes

Output
[]


## 5 — One trade-off I had to make
I chose named volumes over bind mounts for the database because named volumes provide stable, reusable persistent storage that is easy to reattach to new containers.
They also isolate application data from host-specific paths and reduce operational problems related to host directory structure and permissions.
If I had used a bind mount instead, I would gain more direct visibility into the host files, but I would also take on more risk around permissions, path management, and accidental modification.

## 6 — One thing I'm still unsure about
I still want more clarification on production-grade Postgres backups in Docker, especially how pg_basebackup, WAL archiving, and point-in-time recovery fit together in practice.
