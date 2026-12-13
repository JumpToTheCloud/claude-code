---
name: kind-local-cluster
description: Create, start, stop, delete and use a local Kind cluster for Kubernetes development - pinning its Kubernetes version by node image digest, loading locally built images, and connecting this plugin's Kubernetes MCP server to it through the dedicated kubeconfig ~/.kube/claude-mcp.kubeconfig. Use when the user wants a local cluster, mentions kind, needs to change the local Kubernetes version, gets ImagePullBackOff for an image built locally, or when the kubernetes MCP server fails to start or reports "no current-context" / no contexts defined.
---

# Local Kind cluster

## 0. Prefer the project's own targets

Run `make help` and look for targets such as `kind-create`, `kind-start`, `kind-stop` and
`kind-delete`, and read the repo's `CLAUDE.md`. If they exist, use them: they carry the
project's cluster name and config file. The raw commands below are for projects without them.

## 1. Lifecycle

```sh
kind create cluster --name <name> --config <kind-config.yaml>
kind get clusters
kind delete cluster --name <name>
```

The kubectl context is `kind-<name>`. Kind has no stop or start command. Stop and start the node
containers instead; the cluster keeps its state:

```sh
docker stop $(kind get nodes --name <name>)
docker start $(kind get nodes --name <name>)
kubectl --context kind-<name> wait --for=condition=Ready nodes --all --timeout=120s
```

## 2. Pin the Kubernetes version

Set the node image in the kind config, **with its `@sha256` digest**:

```yaml
nodes:
  - role: control-plane
    image: kindest/node:v1.36.4@sha256:<digest>
```

Take the tag and digest from the release notes of the kind version that is installed
(`kind version`): each kind release lists the images built for it, and the digest is what
guarantees the image matches that release. When you upgrade kind, take the new digest from its
release notes. A changed image applies only to newly created clusters, so recreate the cluster.

## 3. Use locally built images

```sh
docker build -t example.com/app:dev .
kind load docker-image example.com/app:dev --name <name>
```

Use a fixed tag, not `:latest`. With `:latest` Kubernetes defaults to `imagePullPolicy: Always`,
tries to pull from the registry and fails with `ImagePullBackOff`. With another tag, or with
`imagePullPolicy: IfNotPresent`, the loaded image is used.

## 4. Connect the Kubernetes MCP server

This plugin's MCP server reads **only** `~/.kube/claude-mcp.kubeconfig`, never `~/.kube/config`.
If that file is missing, the server does not start. Write only the local cluster into it:

```sh
kind get kubeconfig --name <name> > ~/.kube/claude-mcp.kubeconfig
chmod 600 ~/.kube/claude-mcp.kubeconfig
```

Then reconnect the server from `/mcp`. Rules:

- Never copy `~/.kube/config`, or any kubeconfig with a non-local context, into that file. It
  is the only thing that keeps the MCP server off real clusters. The read-only tools are
  approved automatically because of it.
- Write the file again after recreating the cluster, because the certificates and the API port
  change.
- One local cluster at a time: the file holds whichever cluster was written last.

## 5. Troubleshooting

- Node containers: `docker ps -a --filter label=io.x-k8s.kind.cluster=<name>`
- Cluster reachable: `kubectl --context kind-<name> get nodes`
- Full logs for a bug report: `kind export logs --name <name>`
- The MCP server reports no contexts: the dedicated kubeconfig is missing or empty. See section 4.

## References

- Quick start: https://kind.sigs.k8s.io/docs/user/quick-start/
- Configuration: https://kind.sigs.k8s.io/docs/user/configuration/
- Releases and node images: https://github.com/kubernetes-sigs/kind/releases
- kubernetes-mcp-server: https://github.com/containers/kubernetes-mcp-server
