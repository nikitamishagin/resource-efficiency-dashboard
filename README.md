# Resource Efficiency Dashboard

A Grafana dashboard that finds over-provisioned and throttled containers in Kubernetes and recommends CPU and RAM
requests and limits for them. It needs only Prometheus metrics from cAdvisor and kube-state-metrics, with no operator or
agent to install.

<img src="images/preview-2.png" alt="Resource recommendations table" width="100%">

Source code, releases and issues are on [GitHub](https://github.com/nikitamishagin/resource-efficiency-dashboard).

## Quick start

1. In Grafana, open **Dashboards > New > Import**.
2. Enter the ID `24131` and click **Load**. The dashboard page is
   [Resource Efficiency on grafana.com](https://grafana.com/grafana/dashboards/24131-resource-efficiency/).
3. Select your Prometheus data source and click **Import**.

Alternatively, upload
[`dashboard.json`](https://github.com/nikitamishagin/resource-efficiency-dashboard/blob/main/dashboard.json) from this
repository on the same page.

## Requirements

Prometheus with these metrics:

- cAdvisor (kubelet): `container_cpu_usage_seconds_total`, `container_cpu_cfs_periods_total`,
  `container_cpu_cfs_throttled_periods_total`, `container_memory_working_set_bytes`;
- kube-state-metrics: `kube_pod_info`, `kube_pod_container_info`, `kube_pod_owner`,
  `kube_pod_container_resource_requests`, `kube_pod_container_resource_limits`,
  `kube_pod_container_status_restarts_total`, `kube_pod_container_status_last_terminated_reason`,
  `kube_pod_container_status_last_terminated_timestamp`.

The [kube-prometheus-stack](https://github.com/prometheus-community/helm-charts/tree/main/charts/kube-prometheus-stack)
chart provides both. The throttling metrics exist only for containers with a CPU limit.

The dashboard is built with Grafana 12.3.1.

## How recommendations are calculated

Each recommendation is based on the container's usage over the selected period, with a margin and a minimum:

| Value       | Usage           | Margin                                                         | Minimum |
|-------------|-----------------|----------------------------------------------------------------|---------|
| CPU request | 75th percentile | none                                                           | 10m     |
| CPU limit   | 95th percentile | 20%, then adjusted for throttling                              | 10m     |
| RAM request | 95th percentile | none                                                           | 10 MiB  |
| RAM limit   | peak            | 2% to 25%, by variability; 125% of the limit after an OOM kill | 10 MiB  |

CPU usage is a 5-minute rate, RAM usage is the working set. The table shows one row per owner and container, with the
highest value among its pods. Containers without a CPU limit get no CPU limit recommendation.

The CPU limit starts from the 95th percentile of CPU usage plus 20%. Even slight throttling raises it to the current
limit, and more throttling raises it above. Without throttling, the usage data cannot show short bursts, so the
recommendation may be too low: check the CPU Throttle Rate panel before you lower a limit. See
[CPU limit formula](#cpu-limit-formula).

The RAM limit is the peak working set plus a margin that depends on how much memory use varies: 2% for stable use,
up to 25% for use that swings from near zero to the peak. The result is at least 10 MiB. Choose a period that covers
the full cycle of the workload, such as a week for weekly jobs. A container that is OOM killed cannot use more than its
limit, so its peak does not show how much memory it needs. If the container was OOM killed and restarted during the
period, the recommendation is 1.25 × the current limit. See [RAM limit formula](#ram-limit-formula).

## What the dashboard shows

<img src="images/preview-1.png" alt="Resource Efficiency Dashboard overview" width="100%">

- **Average CPU/RAM Requests Usage**: total usage of the selected containers as a share of their requests.
- **Average CPU/RAM Limits Usage**: usage above the request as a share of the range from request to limit. It is
  calculated for each container and then averaged. Containers without limits are not counted.
- **Idle in the selected namespace**: the share of requested CPU and RAM that is not used, based on the 75th percentile
  of usage. It covers the whole namespace and ignores the pod and container filters.
- **Perfect resources ratio**: GiB of RAM per CPU core, based on the 75th percentile of usage. Shows no data if the
  selected containers use no CPU.
- **Using CPU/RAM Requests** and **Using CPU/RAM Limits**: the same values for each container over time.
- **CPU Throttle Rate (%)**: the share of CPU periods in which the container was throttled. Shows no data for
  containers that had no CPU periods in the last 5 minutes, such as idle ones.
- **RAM Limit and OOM Kills**: the memory limit of each workload and container over time. The line stays continuous
  when pods are recreated, so a step shows a limit change; all ReplicaSets of a Deployment form one line. Red dashed
  lines mark OOM kills at the exact termination time; hover the marker to see the container, pod and workload. Turn
  the lines on and off with the **OOM kills** toggle at the top of the dashboard.
- **Resource recommendations by container parent**: current and recommended requests and limits for each owner and
  container. Pods of a Deployment appear under their ReplicaSet.

## How to use the dashboard

1. Select the namespace and the period (1d to 30d). Optionally, select pods and containers.
2. Compare the current and recommended values in the table.
3. Before you lower a CPU limit, check the CPU Throttle Rate panel. Before you change a RAM limit, check the RAM Limit
   and OOM Kills panel.
4. Change requests and limits in your manifests and check the dashboard again after a few days.

## Using it with HPA

The HPA utilization target is measured against requests: with a target of 70%, HPA keeps average usage at about
0.7 × requests per replica. Requests that are too low cause too many replicas, and requests that are too high cause too
few, larger pods. Set requests with the dashboard first, then tune the HPA target. If throttling is high, raise the CPU
limit; if containers are OOMKilled, raise memory requests and limits.

## Comparison with VPA

The [Vertical Pod Autoscaler](https://kubernetes.io/docs/concepts/workloads/autoscaling/vertical-pod-autoscale/) sets
requests automatically from usage history and, by default, scales limits in proportion to them, keeping the ratio you
set. It runs its own components in the cluster and does not use CPU throttling. The dashboard needs only Prometheus: it
shows current and recommended values, and you apply the changes. You can use it to choose initial requests and limits
and the `minAllowed` and `maxAllowed` bounds for VPA. See [Dashboard and VPA in detail](#dashboard-and-vpa-in-detail).

## CPU limit formula

<details>
<summary>Show the formula and its explanation</summary>

The metric `container_cpu_usage_seconds_total` is a counter of CPU time. Prometheus scrapes it at intervals (typically
30 to 60 seconds), and the dashboard uses its 5-minute rate, so short CPU spikes are not visible. Usage alone cannot
show the right limit in two cases:

- the container uses less CPU than its limit and is not throttled;
- the container is throttled for a large part of its runtime (more than 40%).

In the first case, rely on CPU usage with a small margin. In the second case, raise the limit in several steps.

The recommended CPU limit is:

$`y(x) = B + \max(L - B,\ 0) \bigl(1 - e^{-1000 x}\bigr) + 2L \bigl(1 - e^{-x}\bigr), \qquad B = \max(1.2\,u,\ 10m)`$

where:

- $x$ — the throttling value: the share of throttled CPU periods among all CPU periods, from 0 to 1;
- $u$ — the CPU usage;
- $L$ — the current CPU limit;
- $B$ — the base value: the CPU usage with a 20% margin, but at least 10m.

The 95th percentile over the selected period is used for both $x$ and $u$.

The formula has three parts:

- Without throttling, the result is the base value. The margin is needed because a container with a constant load is
  heavily throttled when its limit is equal to its average usage.
- The first exponent grows very fast. Even slight throttling means that estimating the limit by average consumption is
  incorrect, so the result rises from the base value to the current limit.
- The second exponent grows slowly and increases the limit in proportion to throttling. By about 10% at 5% throttling,
  by 36% at 20% and by 126% at 100%.

So when throttling is slight, the recommendation stays close to the current limit. This is the sign that the limit is
well chosen. Without throttling, the recommendation can drop far below the current limit, and it may be too low for
containers with short bursts of work. With very high throttling, the value is uncertain. In both cases, you will likely
need to adjust the limit again.

The best limit is the smallest one at which throttling stays close to zero. Much depends on the application and its
workload profile.

</details>

## RAM limit formula

<details>
<summary>Show the formula and its explanation</summary>

When a container goes over its memory limit, it is OOM killed at once. So the limit must cover the highest memory use,
not a typical one, and the recommendation uses the peak working set.

The recommended RAM limit is:

$
`y = \begin{cases} \max(1.25\,L,\ 10\ \text{MiB}) & \text{if the container was OOM killed} \\ \max\bigl(M\,(1.02 + 0.23\,v),\ 10\ \text{MiB}\bigr) & \text{otherwise} \end{cases}, \qquad v = \frac{M - P_5}{M}`$

where:

- $M$ — the peak working set over the selected period;
- $P_5$ — the 5th percentile of the working set over the selected period;
- $v$ — the variability, from 0 for stable memory use to 1 for use that swings from zero to the peak;
- $L$ — the current memory limit.

The peak is measured over the whole period, so it already includes the ups and downs of memory use, and the margin does
not have to predict them. It covers what the data misses: spikes shorter than the scrape interval. Such spikes are
more likely when memory use changes a lot, so the margin grows linearly with the variability, from 2% for stable use
to 25% for use that swings from zero to the peak. The 5th percentile is used instead of the minimum, so that the low
memory use right after a container starts does not count. This works only if the period covers the full cycle of the
workload: a job that runs once a week needs a period of at least 7 days.

A container counts as OOM killed when `kube_pod_container_status_last_terminated_reason` has the reason `OOMKilled`
during the period and `kube_pod_container_status_restarts_total` increased in the period. The second condition skips
containers whose last OOM kill happened before the period.

The peak working set does not show how much memory an OOM-killed container needs: its usage never went above the
limit, and the spike before the kill is usually shorter than the scrape interval, so Prometheus does not record it.
That is why the recommendation is 1.25 × the current limit, whatever the peak. If the container is OOM killed again
after you apply it, the next recommendation is raised by another 25%. Containers without a memory limit always get the
formula for containers that were not OOM killed.

After a restart, the old and new containers of the same pod have separate working set series for a short time. The
dashboard takes the maximum of them, not the sum, so their memory is not added together.

</details>

## Dashboard and VPA in detail

<details>
<summary>Show the comparison table</summary>

<table>
  <tr>
    <th>Aspect</th>
    <th>Resource Efficiency Dashboard</th>
    <th>VPA</th>
  </tr>
  <tr>
    <td>What it does</td>
    <td>Shows usage and recommends requests and limits. You apply them.</td>
    <td>Sets requests from observed usage automatically, or only recommends them in <code>Off</code> mode.</td>
  </tr>
  <tr>
    <td>Installation</td>
    <td>Import into Grafana. Uses existing Prometheus metrics.</td>
    <td>Recommender, updater and admission controller run in the cluster. Workloads are configured with
      <code>VerticalPodAutoscaler</code> objects.</td>
  </tr>
  <tr>
    <td>Limits</td>
    <td>Separate recommendations for CPU limits (usage and throttling) and RAM limits.</td>
    <td>By default (<code>controlledValues: RequestsAndLimits</code>) scales limits in proportion to requests and keeps
      the ratio you set, so a bad ratio stays bad. <code>RequestsOnly</code> leaves limits unchanged.</td>
  </tr>
  <tr>
    <td>Calculation</td>
    <td>Percentiles and the peak of usage over the selected period, see
      <a href="#how-recommendations-are-calculated">How recommendations are calculated</a>.</td>
    <td>Decaying histograms of usage with a 24h half-life. The target is the 90th percentile plus a 15% margin, at
      least 25m CPU and 250 MiB memory per pod.</td>
  </tr>
  <tr>
    <td>Where to see results</td>
    <td>A table of current and recommended values, and charts of usage over time.</td>
    <td>The <code>status.recommendation</code> field of the VPA object: target, lower and upper bounds.</td>
  </tr>
  <tr>
    <td>Spikes and throttling</td>
    <td>Uses 5-minute rates, so short spikes are smoothed. Uses throttling for the CPU limit. Raises the RAM limit
      after an OOM kill (at least ×1.25 of the current limit).</td>
    <td>Fetches usage every minute. Does not use throttling. Raises memory after an OOM kill (×1.2, at least
      100 MiB more).</td>
  </tr>
  <tr>
    <td>Applying changes</td>
    <td>You change the manifests and roll them out.</td>
    <td><code>Recreate</code> (default) evicts pods through the Eviction API and respects PodDisruptionBudgets.
      <code>InPlaceOrRecreate</code> (GA in VPA 1.6, Kubernetes 1.33+) resizes pods in place when possible.</td>
  </tr>
  <tr>
    <td>Node size</td>
    <td>You see the values before you apply them.</td>
    <td>A recommendation can exceed the node size or quota and leave pods Pending. <code>maxAllowed</code> caps
      it.</td>
  </tr>
  <tr>
    <td>HPA</td>
    <td>Set requests first, then tune the HPA target.</td>
    <td>Should not be used with HPA on the same CPU or memory metric. Can be combined with HPA on other metrics.</td>
  </tr>
  <tr>
    <td>Using both</td>
    <td>Choose initial requests and limits and the <code>minAllowed</code> and <code>maxAllowed</code> bounds.</td>
    <td>Run in <code>Off</code> mode as a second source of recommendations.</td>
  </tr>
</table>

VPA values are defaults from the
[VPA documentation](https://github.com/kubernetes/autoscaler/tree/master/vertical-pod-autoscaler/docs) and may differ
between versions. See also the [known limitations][vpa-limits] page.

[vpa-limits]: https://github.com/kubernetes/autoscaler/blob/master/vertical-pod-autoscaler/docs/known-limitations.md

</details>

## Contributing and license

Contributions are welcome, see
[CONTRIBUTING.md](https://github.com/nikitamishagin/resource-efficiency-dashboard/blob/main/CONTRIBUTING.md). The
dashboard is licensed under the
[Apache License 2.0](https://github.com/nikitamishagin/resource-efficiency-dashboard/blob/main/LICENSE).

If the dashboard helps you, a star on GitHub is appreciated.
