# Benchmarks

`scripts/bench.sh` measures Hemlock on SQLite and PostgreSQL 19, and the original Keycloak 26.8.4 on PostgreSQL 19 for comparison.

## Run it

You need Linux with at least 8 processors, Docker, and [mise](https://mise.jdx.dev) for Blood and the other tools. Close other programs first, because they take time from the servers.

```sh
mise install
mise exec -- scripts/bench.sh
```

A run takes about 15 minutes. It prints the tables and writes them to `target/bench/results.md`, and all numbers to `target/bench/results.json`.

| Option | Default | Meaning |
| --- | --- | --- |
| `--seconds N` | 10 | How long each measurement runs |
| `--warmup N` | 20 | Load before each kind of work that does not count. Java compiles its code during that time |
| `--users N` | 1000 | How many people the realm has |
| `--clients "N N"` | `"1 8 32"` | How many clients send requests at the same time |
| `--image IMAGE` | `ghcr.io/bunkerlab-net/hemlock:latest` | The Hemlock image to measure |
| `--no-keycloak` | | Measure only Hemlock |

To measure your own changes, build an image first:

```sh
docker build -t localhost/hemlock:bench .
mise exec -- scripts/bench.sh --image localhost/hemlock:bench
```

On a smaller machine, choose the processors yourself, such as `BENCH_SERVER_CPUS=0-1 BENCH_DATABASE_CPUS=2 BENCH_LOAD_CPUS=3`.

`scripts/bench-lymph.sh` measures decisions of authorization services with many resources and policies.

## What it measures

Each server runs in a container with processors 0 to 3 and 2 GiB of memory. The database has processors 4 and 5, and the load has the rest. All servers import the same realm, run with their default settings and use plain HTTP.

- **Start** is the time from the start of the process until `/health/ready` answers, with a database that already has its tables.
- **Discovery document** is a GET of `/.well-known/openid-configuration`.
- **Token for a service** is the client credentials grant with a secret.
- **Renew tokens** is the refresh token grant. Each client signs in once and then keeps renewing.
- **Sign in with a password** is the whole way of a browser: open the login page, send the password, and exchange the code for tokens. Passwords are stored with Keycloak's default, Argon2id with 7 MiB and 5 iterations. That hash is most of the work on purpose, because it slows down guessing.

Each client sends its next request when the answer arrives. Compare latency only between rows with the same number of clients. Memory for Keycloak depends on the limit of the container, because Java takes a share of it for its heap.

Renewals show a difference in design. Keycloak keeps sessions in memory and made about one database transaction for 30 to 100 renewals. Hemlock keeps all state in the database, so a sign-out counts on every replica at once, and it makes 4 transactions for each renewal.
