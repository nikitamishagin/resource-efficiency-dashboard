# Contributing

Thanks for your interest in contributing to **Resource Efficiency Dashboard**!

Contributions of all sizes are welcome — from fixing typos and improving wording, to refining PromQL, enhancing panels,
adjusting recommendation logic, or adding clearer examples for real-world workloads. If you’re not sure where to start,
open an issue with what you observed (a screenshot + short description is perfect), or propose a small improvement via
pull request.

To make contributing easy, start by setting up a reproducible local environment and validating that the dashboard works
end‑to‑end. Once you can run Prometheus + Grafana and see metrics flowing, you’ll be able to safely iterate on panels,
queries, and dashboard structure and verify your changes before submitting a PR.

## How to prepare the local development environment

You need `minikube`, `kubectl`, `helm`, `jq`, `curl` and Python 3. Start the cluster and install everything:

```bash
minikube start
dev/setup.sh
```

The script works only with the `minikube` context. It installs:

- Prometheus from the `kube-prometheus-stack` chart, available at `http://<your-minikube-ip>:30090`;
- Grafana with the image renderer, available at `http://<your-minikube-ip>:30300` (login `admin`, password `admin`);
- test workloads in the `red-test` namespace, see `dev/workloads.yaml`.

If the cluster already has a `prometheus` or `grafana` release from another chart or version, the script stops and lists
it.

## How to test your changes

Edit `dashboard.json`, then import it into the local Grafana:

```bash
dev/deploy-dashboard.sh
```

Before submitting a PR, run all checks:

```bash
dev/check.sh
```

It validates the JSON, imports the dashboard, runs every panel query for each test workload, and saves images to
`dev/out/`. Look at the images to make sure that the panels are displayed correctly. After a fresh installation, the
script waits a few minutes for the first metrics.

## Claude Code

The repository includes a configuration for [Claude Code](https://claude.com/claude-code): project rules in `CLAUDE.md`,
the `test-dashboard` skill, the Grafana skills plugin and a read-only Grafana MCP server. Agents are not allowed to
commit or push; you do this yourself.
