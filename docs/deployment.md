# Deploy Hemlock

Use this setup for development and testing only. Hemlock's cryptography hasn't been audited.

## Run locally

Install Docker with BuildKit, Bash, `curl`, `openssl`, `sha256sum`, `jq`, and the tools in `mise.toml`. From the repository root, run:

```sh
scripts/cluster-up.sh
KUBECONFIG="$PWD/.tmp/kind-hemlock.yaml" tilt up --context kind-hemlock
```

The first command creates a single-node Kind cluster and installs Istio 1.32.2, network policy enforcement, and the metrics server. It doesn't change your current context. Tilt starts PostgreSQL 19 from the subchart and three replicas, rebuilds the image when Blood sources change, and selects `pretty` logs. `deploy/kind/values.yaml` has the settings. The database keeps its data until you delete the cluster.

All three replicas share the control-plane node, so you can test pod failures but not node failures. On larger clusters, the scheduler prefers to spread replicas across nodes.

In another terminal, forward the gateway to a free local port:

```sh
KUBECONFIG="$PWD/.tmp/kind-hemlock.yaml" kubectl --context kind-hemlock \
  -n istio-system port-forward service/istio-ingressgateway 8080:80
```

Open `http://hemlock.localhost:8080/robots.txt`. Stop Tilt and the port forward, then run `scripts/cluster-down.sh`. To test rollouts and database failure instead, run `scripts/cluster-e2e.sh` with no existing `hemlock` cluster. It creates and removes its own cluster.

## Run one container with SQLite

SQLite needs no other server, but it supports one replica only. Hemlock creates the file if it doesn't exist. Keep it on a volume:

```sh
docker run --rm -it -p 8080:8080 -v hemlock:/home/hemlock \
  -e HEMLOCK_DB_URL=sqlite:hemlock.sqlite -e HEMLOCK_LOG_FORMAT=pretty \
  ghcr.io/bunkerlab-net/hemlock:latest
```

The server runs as the user `hemlock`, number 65532, and never as root. `/home/hemlock` is its home and working directory. Everything else in the image belongs to root, so a file directly in `/` can't be created. `sqlite:hemlock.sqlite` is relative to the working directory, and `sqlite:/home/hemlock/hemlock.sqlite` and `sqlite:///home/hemlock/hemlock.sqlite` are absolute.

## Install the chart

Use Kubernetes 1.33 or later with native sidecars, Istio sidecar injection, the metrics API, and a CNI or controller that enforces `NetworkPolicy`. The chart uses Istio `Gateway` and `VirtualService` with the existing `istio: ingressgateway` deployment. This avoids separate Gateway API CRDs and limits retries to reads.

Local traffic uses HTTP on port 80. To terminate TLS at the gateway, create a TLS Secret in the ingress gateway namespace, set `gateway.tls.credentialName` to its name, and set `gateway.tls.enabled=true`. The gateway redirects HTTP to HTTPS on port 443 and requires TLS 1.2 or later.

On the local cluster, use the following commands **instead of Tilt**:

```sh
export KUBECONFIG="$PWD/.tmp/kind-hemlock.yaml"
docker build -t ghcr.io/bunkerlab-net/hemlock:local .
kind load docker-image --name hemlock ghcr.io/bunkerlab-net/hemlock:local
helm dependency update deploy/helm/hemlock
helm --kube-context kind-hemlock install hemlock deploy/helm/hemlock \
  --namespace hemlock --values deploy/kind/values.yaml --wait
```

For other clusters, set `image.digest` and `gateway.host`. Use the digest of a release, because the registry deletes older images of single commits. The chart defaults to `ecs` logs.

Choose where the database runs. SQLite isn't supported by the chart:

- **Your own PostgreSQL 19.** Create the Secret `hemlock-db` in the release namespace with the connection URL in key `url`, or set `database.existingSecret` and `database.existingSecretKey`. Never pass a URL to Helm.
- **PostgreSQL from the subchart.** Set `postgresql.enabled=true`. The chart generates the passwords. This is one server without a replica, so it isn't highly available.

See the [chart parameters](../deploy/helm/hemlock/README.md).

## Scrape metrics

Discover pods using `prometheus.io/*` annotations, or set `metrics.serviceMonitor.enabled=true` with Prometheus Operator. Use the `prometheus` service account in `monitoring` and label the scraper pod `app.kubernetes.io/name: prometheus`. To change the identity, set `metrics.namespace` and `metrics.serviceAccount`.

Follow [Istio's STRICT mTLS scrape configuration](https://istio.io/v1.32/docs/ops/integrations/prometheus/#tls-settings). Scrape each pod IP directly over HTTPS on port 9000 at `/metrics` with Istio-issued client certificates. The `scrape` pod in `deploy/kind/probes.yaml` shows the certificate mounts. Metrics merging is off to prevent a second, plaintext scrape endpoint. Istio rewrites kubelet probes locally and stops its native sidecar after Hemlock exits.

## Run without a container

CI builds `hemlock-<version>-<triple>.zip` for Linux on amd64 and arm64 and for macOS on arm64. They are in the artifacts of each run. A build without a tag has its commit in the version.

The Linux binary is static, so it runs on every distribution. The macOS binary is not notarized, so macOS blocks a copy that a browser downloaded. Allow it with `xattr -d com.apple.quarantine hemlock`.

To build the same file for your own system, run `scripts/build-binary.sh <version>`. Linux needs `musl-tools`.
