#!/usr/bin/env bash
# Materialise an OLM bundle directory with the same deployment and permissions as Helm.
set -euo pipefail
cd "$(dirname "$0")/.."
image=${1:?Pass a fully qualified image with its digest}
[[ $image =~ ^[^/]+/.+@sha256:[a-f0-9]{64}$ ]] || { echo 'Expected a fully qualified image with a SHA-256 digest' >&2; exit 2; }
bundle=.tmp/operator-bundle
mkdir -p "$bundle/manifests" "$bundle/metadata"
cp deploy/operator/crds/*.yaml "$bundle/manifests/"
cp deploy/operator/metadata/annotations.yaml "$bundle/metadata/"
helm template hemlock-operator deploy/operator --set bundle=true --set-string "image=$image" >"$bundle/manifests/hemlock-operator.clusterserviceversion.yaml"
