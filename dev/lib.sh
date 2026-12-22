# Shared settings and helpers. Source this file; do not run it.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."

CONTEXT=minikube
MONITORING_NS=monitoring
DASHBOARD=${DASHBOARD:-dashboard.json}
DASHBOARD_UID=resource-efficiency
GRAFANA_AUTH=admin:admin

die() { echo "ERROR: $*" >&2; exit 1; }

require_minikube() {
  [ "$(minikube -p "$CONTEXT" status -f '{{.APIServer}}' 2>/dev/null)" = Running ] ||
    die "minikube is not running. Ask the user to run: minikube start"
  [ "$(kubectl config current-context)" = "$CONTEXT" ] ||
    die "the current kubectl context is not '$CONTEXT'"
  MINIKUBE_IP=$(minikube -p "$CONTEXT" ip)
  export GRAFANA_URL="http://$MINIKUBE_IP:30300"
  PROMETHEUS_URL="http://$MINIKUBE_IP:30090"
}

prom_value() {
  curl -sS -m 10 -G "$PROMETHEUS_URL/api/v1/query" --data-urlencode "query=$1" 2>/dev/null |
    jq -r '.data.result[0].value[1] // 0' 2>/dev/null || echo 0
}

# Waits until every running test container has 5 minutes of CPU history. With less data,
# the [5m] rates are too low and the graphs are empty.
wait_for_metrics() {
  local deadline=$((SECONDS + ${1:-480})) running ready
  while true; do
    running=$(prom_value 'sum(kube_pod_container_status_running{namespace="red-test"})')
    ready=$(prom_value 'count(container_cpu_usage_seconds_total{namespace="red-test",container!="",container!="POD"} offset 5m)')
    if [ "${running:-0}" -gt 0 ] && [ "${ready:-0}" -ge "$running" ]; then
      echo "Metrics ready: $ready containers"
      return
    fi
    [ "$SECONDS" -lt "$deadline" ] || die "metrics are not ready: ${ready:-0} of ${running:-0} containers have 5 minutes of history"
    sleep 5
  done
}
