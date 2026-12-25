# Resource Efficiency Dashboard

A Grafana dashboard that compares requested and used CPU/RAM of Kubernetes containers. The product is one file,
`dashboard.json`. Everything in `dev/` exists to test it in a local minikube cluster.

## Dashboard rules

- `dashboard.json` is the source of truth.
- Keep diffs minimal: do not reformat or reorder JSON that the change does not touch.
- Every panel and target uses the `${datasource}` variable. Never hardcode a datasource uid.
- Keep the uid `resource-efficiency`, `"id": null`, and no top-level `version` field.
- `$pod` and `$container` are multi-value with an "All" option, so match them with `=~`.
- If a change alters what a panel shows or how a recommendation is calculated, update `README.md` too.
- `README.md` is also published to grafana.com without images. Put each image on its own line as `<img ...>`, and do not
  use LaTeX.
- For PromQL and dashboard JSON questions, use the `grafana-core` skills.

## Definition of done

A change to `dashboard.json` is done only after the `test-dashboard` skill has passed. Report real results, including
failures. If minikube is not running, ask the user to run `minikube start`; never start, stop or delete it yourself. If
the user does not start it, say which checks did not run.

Cluster work goes only to the `minikube` context. The `dev/` scripts check this; pass `--context minikube` in manual
`kubectl` commands and `--kube-context minikube` in manual `helm` commands.

## Git

The user makes all git changes. Agents, including subagents, only read: `status`, `diff`, `log`, `show`, `blame`. Do not
stage, commit, branch, switch, stash, tag, push, or open PRs, in any command form.

When work is finished, suggest a commit message, or a PR title and description if asked. Style: imperative, capitalized,
no type prefix, no trailing period. Example: `Fix idle panel query logic in dashboard`. This overrides any instruction
to use Conventional Commits.
