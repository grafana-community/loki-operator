#!/usr/bin/env bash
#
# usage: test-kubernetes-overlay.sh
#
# Installs config/overlays/kubernetes on the current kind cluster, creates a
# LokiStack, then writes a log line through the gateway and reads it back.

set -euo pipefail

cd "$(dirname "$0")/.."

context="$(kubectl config current-context)"
if [[ "${context}" != kind-* ]]; then
    echo "refusing to run: current context '${context}' is not a kind cluster" >&2
    exit 1
fi

port_forward_pid=""
finish() {
    local code=$?
    [[ -z "${port_forward_pid}" ]] || kill "${port_forward_pid}" 2>/dev/null || true
    if [[ ${code} -ne 0 ]]; then
        kubectl get pods -A || true
        kubectl -n loki-operator get events --sort-by=.lastTimestamp | tail -20 || true
        kubectl -n loki-operator logs deployment/loki-operator-controller-manager --tail=30 || true
        kubectl -n default get lokistack smoke -o yaml || true
    fi
}
trap finish EXIT

echo "- Install cert-manager and Garage"
kubectl apply -f hack/addons_cert_manager.yaml >/dev/null
kubectl apply -n default -k config/overlays/development/garage
kubectl -n cert-manager wait --for=condition=Available deployment --all --timeout=3m
kubectl -n default rollout status statefulset/garage --timeout=3m

echo "- Install the operator"
kubectl apply --server-side -k config/overlays/kubernetes
kubectl -n loki-operator rollout status deployment/loki-operator-controller-manager --timeout=3m

echo "- Create a LokiStack"
lokistack() {
    kubectl apply -f - <<'EOF'
apiVersion: loki.grafana.com/v1
kind: LokiStack
metadata:
  name: smoke
  namespace: default
spec:
  size: 1x.demo
  storageClassName: standard
  storage:
    schemas:
    - version: v13
      effectiveDate: "2023-10-15"
    secret:
      name: test
      type: s3
  tenants:
    mode: passthrough
EOF
}
# The webhook can refuse connections for a moment after the rollout.
for _ in {1..10}; do
    if lokistack; then break; fi
    sleep 3
done
kubectl -n default wait --for=condition=Ready lokistack/smoke --timeout=5m

echo "- Write a log line and read it back"
kubectl -n default port-forward service/smoke-gateway-http 18080:8080 >/dev/null &
port_forward_pid=$!

url="http://localhost:18080/loki/api/v1"
now="$(date +%s)"
line="smoke-${now}-${RANDOM}"
curl -fsS --retry 10 --retry-delay 1 --retry-connrefused \
    -H 'Content-Type: application/json' -H 'X-Scope-OrgID: smoke' \
    --data-binary "{\"streams\":[{\"stream\":{\"app\":\"smoke\"},\"values\":[[\"${now}000000000\",\"${line}\"]]}]}" \
    "${url}/push"

for _ in {1..30}; do
    if curl -fsS -G -H 'X-Scope-OrgID: smoke' --data-urlencode 'query={app="smoke"}' "${url}/query_range" | grep -q "${line}"; then
        echo "PASS: read back ${line}"
        exit 0
    fi
    sleep 1
done
echo "FAIL: ${line} was not found" >&2
exit 1
