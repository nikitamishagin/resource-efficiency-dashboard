#!/usr/bin/env bash
# Runs every automated check: static, import, queries and rendering.
source "$(dirname "$0")/lib.sh"

python3 dev/check_static.py "$DASHBOARD"
require_minikube
dev/deploy-dashboard.sh
wait_for_metrics

dev/render.sh &
render_pid=$!
failed=0
python3 dev/check_queries.py "$DASHBOARD" || failed=1
wait "$render_pid" || failed=1
[ "$failed" = 0 ] || die "checks failed"
echo "All automated checks passed. Now look at the images in dev/out/."
