#!/usr/bin/env python3
"""Runs every dashboard query against the local Grafana. Usage: check_queries.py [file]

Fails on query errors and on results without a single number. Each query runs for the
whole red-test namespace and for each workload in it.
"""
import base64
import json
import math
import os
import subprocess
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
from concurrent.futures import ThreadPoolExecutor

NAMESPACE = "red-test"
WORKLOADS = [
    "alpine", "nginx-alpine", "redis", "fake-load", "throttled", "periodic", "steady", "no-limits",
    "multi-container", "oom"
]
SCOPES = {"all": ".+", **{name: f"{name}-.+" for name in WORKLOADS}}
# (workload, panel id, refId) without data by design: no-limits has no limits to compare with,
# the resources ratio (panel 12) and the CPU throttle rate (panel 32) can't be calculated
# for idle workloads without CPU usage, and only the oom workload is OOM killed.
EXPECTED_EMPTY = {("no-limits", panel, "A") for panel in (28, 29, 13, 14, 32, 33)} | {
    ("no-limits", 30, ref) for ref in "EFG"
} | {(workload, panel, "A") for workload in ("alpine", "nginx-alpine") for panel in (12, 32)} | {
    (workload, "OOM kills", "Anno") for workload in WORKLOADS if workload != "oom"
}
AUTH = "Basic " + base64.b64encode(b"admin:admin").decode()


def grafana_url():
    if "GRAFANA_URL" in os.environ:
        return os.environ["GRAFANA_URL"]
    ip = subprocess.run(["minikube", "-p", "minikube", "ip"], capture_output=True, text=True, check=True)
    return f"http://{ip.stdout.strip()}:30300"


def substitute(expr, pod):
    values = {"namespace": NAMESPACE, "pod": pod, "container": ".+", "period": "1d"}
    for name, value in values.items():
        expr = expr.replace("${%s}" % name, value).replace(f"${name}", value)
    return expr


def run(url, target, pod):
    """Returns the numbers in the result; raises RuntimeError if the query fails."""
    now = int(time.time())
    params = {"query": substitute(target["expr"], pod)}
    if target.get("instant"):
        endpoint = "query"
    else:
        endpoint = "query_range"
        params.update(start=now - 1800, end=now, step=60)
    request = urllib.request.Request(
        f"{url}/api/datasources/proxy/uid/prometheus/api/v1/{endpoint}",
        data=urllib.parse.urlencode(params).encode(),
        headers={"Authorization": AUTH},
    )
    try:
        with urllib.request.urlopen(request, timeout=30) as response:
            result = json.load(response)["data"]["result"]
    except urllib.error.HTTPError as error:
        raise RuntimeError(error.read().decode(errors="replace")[:500]) from error
    except (OSError, ValueError) as error:
        raise RuntimeError(str(error)) from error
    samples = [s for series in result for s in series.get("values", [series.get("value")])]
    return [float(value) for _, value in samples]


def main():
    path = sys.argv[1] if len(sys.argv) > 1 else "dashboard.json"
    with open(path, encoding="utf-8") as file:
        dashboard = json.load(file)
    # Annotation queries are checked as panels named after the annotation.
    panels = dashboard["panels"] + [
        {"id": a["name"], "title": a["name"], "targets": [a["target"]]}
        for a in dashboard["annotations"]["list"]
        if a.get("target", {}).get("expr")
    ]
    url = grafana_url()
    jobs = [
        (scope, pod, panel, target)
        for scope, pod in SCOPES.items()
        for panel in panels
        for target in panel.get("targets", [])
        if target.get("expr")
    ]

    def check(job):
        scope, pod, panel, target = job
        try:
            values = run(url, target, pod)
        except RuntimeError as error:
            return f"query error: {error}"
        if any(math.isfinite(v) for v in values):
            return None
        if not values and (scope, panel["id"], target["refId"]) in EXPECTED_EMPTY:
            return None
        return "only NaN or Inf" if values else "empty result"

    with ThreadPoolExecutor(max_workers=4) as pool:
        problems = list(pool.map(check, jobs))
    failed = 0
    for (scope, _, panel, target), problem in zip(jobs, problems):
        if problem:
            failed += 1
            print(f"FAIL [{scope}] panel {panel['id']} {panel['title']!r} {target['refId']}: {problem}")
    print(f"Queries: {len(jobs) - failed} of {len(jobs)} passed")
    return failed > 0 or not jobs


if __name__ == "__main__":
    sys.exit(main())
