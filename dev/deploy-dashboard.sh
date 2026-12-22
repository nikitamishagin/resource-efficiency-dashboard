#!/usr/bin/env bash
# Imports dashboard.json into the local Grafana, the same way the UI import does.
source "$(dirname "$0")/lib.sh"
require_minikube

api() { curl -sS -m 20 --fail-with-body -u "$GRAFANA_AUTH" -H 'Content-Type: application/json' "$@"; }

jq '{dashboard: ., overwrite: true, folderUid: "",
     inputs: [.__inputs[] | {name, type, pluginId, value: "prometheus"}]}' "$DASHBOARD" |
  api -X POST "$GRAFANA_URL/api/dashboards/import" -d @- >/dev/null || die "import failed"

expected=$(jq '.panels | length' "$DASHBOARD")
actual=$(api "$GRAFANA_URL/api/dashboards/uid/$DASHBOARD_UID" | jq '.dashboard.panels | length')
[ "$actual" = "$expected" ] || die "Grafana has $actual panels, expected $expected"
echo "Imported $actual panels: $GRAFANA_URL/d/$DASHBOARD_UID?var-namespace=red-test"
