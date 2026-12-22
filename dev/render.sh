#!/usr/bin/env bash
# Renders the imported dashboard and the recommendations table to dev/out/*.png.
source "$(dirname "$0")/lib.sh"
require_minikube
mkdir -p dev/out
rm -f dev/out/dashboard.png dev/out/recommendations.png

QUERY="var-namespace=red-test&var-pod=\$__all&var-container=\$__all&from=now-30m&to=now&theme=dark&timeout=50"

render() { # path extra-query file
  local type
  type=$(curl -sS -m 60 -u "$GRAFANA_AUTH" -o "dev/out/$3" -w '%{http_code} %{content_type}' \
    "$GRAFANA_URL/render/$1/$DASHBOARD_UID/x?$QUERY&$2")
  [ "$type" = "200 image/png" ] || { rm -f "dev/out/$3"; die "rendering $3 failed: $type"; }
  echo "Rendered dev/out/$3"
}

render d "width=1920&height=2580&kiosk" dashboard.png &
first=$!
render d-solo "width=1920&height=760&panelId=30" recommendations.png &
second=$!
failed=0
wait "$first" || failed=1
wait "$second" || failed=1
exit "$failed"
