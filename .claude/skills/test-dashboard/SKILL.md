---
name: test-dashboard
description: Test dashboard.json in the local minikube cluster - import it into Grafana, run every panel query, render images and inspect them. Use after any change to dashboard.json, and when asked to test, verify, deploy, import or screenshot the dashboard.
---

# Test the dashboard

1. Run `python3 dev/check_static.py`. It needs no cluster. Fix errors before going on.
2. Run `minikube status`. If it is not running, ask the user to run `minikube start` and wait. Never start, stop or
   delete minikube yourself.
3. If the `prometheus` or `grafana` release in namespace `monitoring`, or namespace `red-test`, is missing, run
   `dev/setup.sh` in the background; the first install takes several minutes. If it stops because of existing releases,
   show the list to the user and ask. Never uninstall them or pass `--upgrade` without an answer.
4. Run `dev/check.sh`. It deploys the current `dashboard.json`, waits for metrics, runs all queries for each test
   workload and renders images. Right after setup or a minikube start, metrics can take a few minutes, so use a 10
   minute timeout.
5. Open `dev/out/dashboard.png` and `dev/out/recommendations.png` with the Read tool. Look for "No data", error icons,
   wrong units, clipped text and broken layout. The table must contain ReplicaSet, DaemonSet and StatefulSet owners.
6. Report pass or fail for static checks, import, queries and the visual check, with the output of anything that failed.

To only put the dashboard into Grafana, for example for a manual look, run `dev/deploy-dashboard.sh`. It prints the URL;
the login is `admin`/`admin`.

If a query result is expected to be empty by design, add it to `EXPECTED_EMPTY` in `dev/check_queries.py` and explain
why to the user. Do not use this to hide a failure.

To investigate a single query, use the `grafana` MCP server. It is read-only. If it is not connected because minikube
was down when the session started, ask the user to reconnect it with `/mcp`.
