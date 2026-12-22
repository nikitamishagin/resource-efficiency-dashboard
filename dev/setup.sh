#!/usr/bin/env bash
# Installs Prometheus, Grafana and the test workloads into minikube. Safe to run again.
# Usage: dev/setup.sh [--upgrade]
#   --upgrade  allow replacing a release that was installed from another chart version
source "$(dirname "$0")/lib.sh"

PROMETHEUS_CHART=kube-prometheus-stack PROMETHEUS_VERSION=92.9.0
GRAFANA_CHART=grafana GRAFANA_VERSION=15.5.2

require_minikube

# Do not silently replace releases that this script did not install.
releases=$(helm --kube-context "$CONTEXT" list -A -a -o json)
foreign=$(jq -r --arg ns "$MONITORING_NS" \
  --arg p "$PROMETHEUS_CHART-$PROMETHEUS_VERSION" --arg g "$GRAFANA_CHART-$GRAFANA_VERSION" '
  .[] | select((.name == "prometheus" and (.chart != $p or .namespace != $ns)) or
               (.name == "grafana" and (.chart != $g or .namespace != $ns)))
  | "  \(.namespace)/\(.name)  \(.chart)  \(.updated)"' <<<"$releases")
if [ -n "$foreign" ] && [ "${1:-}" != --upgrade ]; then
  echo "$foreign" >&2
  die "these releases come from another chart, version or namespace. Ask the user what to do with them"
fi

install() { # release chart version repo values
  helm --kube-context "$CONTEXT" upgrade --install "$1" "$2" --version "$3" --repo "$4" \
    --namespace "$MONITORING_NS" --create-namespace -f "$5" --wait --timeout 9m >/dev/null
  echo "Installed $1 ($2 $3)"
}

kubectl --context "$CONTEXT" get namespace "$MONITORING_NS" >/dev/null 2>&1 ||
  kubectl --context "$CONTEXT" create namespace "$MONITORING_NS"
install prometheus "$PROMETHEUS_CHART" "$PROMETHEUS_VERSION" \
  https://prometheus-community.github.io/helm-charts dev/prometheus-values.yaml &
prometheus_pid=$!
install grafana "$GRAFANA_CHART" "$GRAFANA_VERSION" \
  https://grafana-community.github.io/helm-charts dev/grafana-values.yaml &
grafana_pid=$!
kubectl --context "$CONTEXT" apply -f dev/workloads.yaml

failed=0
wait "$prometheus_pid" || failed=1
wait "$grafana_pid" || failed=1
[ "$failed" = 0 ] || die "a Helm release failed, see the output above"
echo "Grafana: $GRAFANA_URL (admin/admin)   Prometheus: $PROMETHEUS_URL"
