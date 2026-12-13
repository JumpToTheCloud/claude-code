# kubernetes-toolkit

Kubernetes development for Claude Code: a Kubernetes MCP server confined to a local cluster, a
guard against running cluster commands on the wrong context, and skills and an agent for
operator development.

## Install

```shell
/plugin install kubernetes-toolkit --marketplace JumpToTheCloud/claude-code
```

## Contents

| Component | What it does |
|---|---|
| MCP server `kubernetes` | [`kubernetes-mcp-server`](https://github.com/containers/kubernetes-mcp-server) `0.2.0` (run with `npx`). It reads **only** `~/.kube/claude-mcp.kubeconfig`. |
| Hook `approve-read-only.sh` | Auto-approves the server's read-only tools (list/get resources, Pods, events, logs, nodes). Write and exec tools keep prompting. |
| Hook `guard-cluster-context.sh` | Asks before a Bash command reaches a context that is not a local cluster: `kubectl`, `helm`, `clusterctl`, and `make install`, `uninstall`, `deploy`, `undeploy`, `run` or `test-e2e`. |
| Skill `kubebuilder-operator` | Scaffolding, CRD types and markers, code generation, Reconcile rules, RBAC and testing with kubebuilder and controller-runtime. |
| Skill `kind-local-cluster` | Kind lifecycle, Kubernetes version pinning, loading images, and connecting the MCP server. |
| Agent `k8s-debugger` | Investigates a failing workload or controller with the read-only MCP tools and returns a short diagnosis. |

## Requirements

- Node.js with `npx`, for the MCP server.
- `jq`, for the guard hook.
- Docker and [kind](https://kind.sigs.k8s.io/) for a local cluster.

## Setup: the dedicated kubeconfig

A developer kubeconfig usually holds real clusters too, and the MCP server can work with every
context in the kubeconfig it is given. So the server never reads `~/.kube/config`. It reads a
kubeconfig that holds only the local cluster:

```sh
kind get kubeconfig --name <cluster> > ~/.kube/claude-mcp.kubeconfig
chmod 600 ~/.kube/claude-mcp.kubeconfig
```

Then run `/mcp` and reconnect `plugin:kubernetes-toolkit:kubernetes`. Write the file again
after recreating the cluster. While the file does not exist, the server fails to start and
does not fall back to `~/.kube/config`.

Never put a kubeconfig with a non-local context in that file. It is what makes it safe to
auto-approve the read-only tools.

## The context guard

The guard checks each segment of a Bash command (split on `;`, `&&`, `||`, `|`). It works out
which context the segment targets: from `kubectl config use-context X`, from
`--context`/`--kube-context`, from an earlier `use-context` in the same command, or from the
current context of the kubeconfig in use (inline `KUBECONFIG=`, `--kubeconfig`, `$KUBECONFIG`,
`~/.kube/config`).

If that context is not local, or cannot be determined, the call turns into a permission prompt
that names the context. It never blocks a command outright. Local commands such as
`kubectl config ...`, `kubectl version --client` or `helm template` are not checked.

By default these contexts count as local: `kind-*`, `k3d-*`, `minikube`, `docker-desktop`,
`orbstack` and `rancher-desktop`. To change that, set an extended regex, for example in
`~/.claude/settings.json`:

```json
{ "env": { "KUBERNETES_TOOLKIT_LOCAL_CONTEXTS": "^(kind-.+|k3d-.+|my-dev-cluster)$" } }
```
