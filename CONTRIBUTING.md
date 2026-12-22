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

After that, you can import the dashboard from the `dashboard.json` file. To do this, go to the Grafana dashboard at
`http://<your-minikube-ip>:30300` and log in with the password `admin`. Then open the `Configuration` tab in the left
menu and click the `+` button in the upper right corner. Select `Import` and upload the `dashboard.json` file.

Now you can add a test workload to your cluster to get some metrics. For example, you can use the following command:

```bash
kubectl apply -f - <<EOF
apiVersion: apps/v1
kind: Deployment
metadata:
  name: fake-load
spec:
  replicas: 3
  selector:
    matchLabels:
      app: fake-load
  template:
    metadata:
      labels:
        app: fake-load
    spec:
      containers:
        - name: fake-load
          image: alpine:3.20
          imagePullPolicy: IfNotPresent
          command: ["/bin/sh", "-c"]
          args:
            - |
              set -eu
              apk add --no-cache stress-ng >/dev/null
              echo "Starting ~40m CPU and 40Mi memory load"
              while true; do
                stress-ng --cpu 1 --cpu-load 4 --vm 1 --vm-bytes 40M --vm-keep --timeout 60s
                echo "Pause 30s"
                sleep 30
              done
          resources:
            requests:
              cpu: "30m"
              memory: "30Mi"
            limits:
              cpu: "100m"
              memory: "100Mi"
EOF
```

Your development environment is ready! New metrics will be available in the dashboard after a few minutes.