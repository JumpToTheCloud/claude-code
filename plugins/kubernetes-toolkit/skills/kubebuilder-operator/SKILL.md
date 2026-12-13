---
name: kubebuilder-operator
description: Develop Kubernetes operators and controllers with kubebuilder and controller-runtime - scaffolding APIs, controllers and webhooks with the kubebuilder CLI, CRD Go types and +kubebuilder markers, regenerating code and manifests, writing an idempotent Reconcile (status conditions, finalizers, owner references, watches, requeue), RBAC markers, and testing with envtest and e2e on Kind. Use whenever working in a kubebuilder project (a PROJECT file at the repo root, api/<version>/*_types.go, internal/controller/), or when the user asks to add a CRD field, an API, a controller or a webhook, change reconcile logic, fix "forbidden" RBAC errors from the manager, or write controller tests.
---

# Kubebuilder operator development

## 0. Read the project first

Before changing anything, read:

- `PROJECT`: layout (`go.kubebuilder.io/v4`), domain, and the resources already scaffolded.
- `Makefile`: the real targets and tool versions (controller-gen, envtest, golangci-lint).
- `go.mod`: the `controller-runtime` and `k8s.io/*` versions. Use the APIs of **those** versions,
  not the latest ones you remember. Look them up on pkg.go.dev for that exact version when unsure.
- The repo's `CLAUDE.md` / `AGENTS.md`.

Project conventions win over this skill.

## 1. Scaffold with the CLI, never by hand

- New API and controller: `kubebuilder create api --group <group> --version <version> --kind <Kind>`.
- Webhook: `kubebuilder create webhook --group <group> --version <version> --kind <Kind>` with
  `--defaulting`, `--programmatic-validation` and/or `--conversion`.
- The CLI updates `PROJECT`, `cmd/main.go` and the kustomize files through the
  `// +kubebuilder:scaffold:*` markers. Never delete those markers.
- Check that `kubebuilder version` can handle the project's layout before you run it.

## 2. Generated files: never edit them

`zz_generated.deepcopy.go`, `config/crd/bases/*`, `config/rbac/role.yaml` and
`config/webhook/manifests.yaml` are generated. Change the Go types or the markers, then run:

```sh
make manifests generate
```

Commit the regenerated files in the same change as their source.

## 3. API types

- `Spec` is the desired state and `Status` the observed state. Keep `+kubebuilder:subresource:status`
  so status is written only through the status subresource.
- Optional fields: `// +optional` plus `json:",omitempty"`. Use a pointer when the zero value is
  a meaningful value that differs from "unset" (`*int32` replicas, `*bool`).
- Validate in the schema rather than in code where possible: `+kubebuilder:validation:Minimum`,
  `Maximum`, `Enum`, `Pattern`, `MinLength`/`MaxLength`, `+kubebuilder:default`, and CEL rules
  with `+kubebuilder:validation:XValidation:rule="...",message="..."` (for example
  `self == oldSelf` for an immutable field).
- Status conditions: `Conditions []metav1.Condition` with `+listType=map` and
  `+listMapKey=type`, plus `ObservedGeneration int64` so clients can tell stale status from fresh.
- Add `+kubebuilder:printcolumn` for the fields people check with `kubectl get`.
- Once a version is served, do not break it: new fields are optional, nothing is renamed or
  removed in place. Breaking changes go into a new version with conversion.
- Follow the Kubernetes API conventions for names, units, and the shape of spec and status
  (see References).

## 4. Reconcile rules

1. **Level-based and idempotent.** Reconcile drives the actual state toward the spec from what
   it reads now, never from "what event happened". Running it twice in a row must be harmless.
2. **Fetch, and ignore NotFound.** `if err := r.Get(ctx, req.NamespacedName, obj); err != nil
   { return ctrl.Result{}, client.IgnoreNotFound(err) }`.
3. **Children inside the cluster:** set the owner with `controllerutil.SetControllerReference`
   and let garbage collection delete them. Create or update them with
   `controllerutil.CreateOrUpdate` or `CreateOrPatch` and a mutate function that sets only the
   fields you own, or with server-side apply.
4. **External resources** (cloud APIs, anything outside the cluster) need a finalizer: add it
   while `DeletionTimestamp` is zero; once it is set, clean up the external resource, then
   remove the finalizer (`controllerutil.AddFinalizer` / `RemoveFinalizer` and `Update`).
   Cleanup must tolerate the resource already being gone.
5. **Watches:** `Owns(&appsv1.Deployment{})` for owned children. Use
   `Watches(obj, handler.EnqueueRequestsFromMapFunc(fn))` for related objects you do not own.
   Add `predicate.GenerationChangedPredicate{}` when status-only updates must not trigger a
   reconcile.
6. **Status:** write it with `r.Status().Update` or `r.Status().Patch`. Set conditions with
   `meta.SetStatusCondition` and set `ObservedGeneration` to `obj.Generation`. Skip the write
   when nothing changed, or every status update triggers another reconcile.
7. **Errors and requeue:** returning an error requeues with exponential backoff. Use
   `ctrl.Result{RequeueAfter: d}` to poll external state that sends no events. Do not return
   a non-empty `Result` together with an error, because the `Result` is then ignored.
8. **Conflicts:** an `apierrors.IsConflict` error means the object you held was stale. Return
   it so the next reconcile reads a fresh copy; do not retry in a loop with the same object.
   `client.MergeFrom` patches avoid many conflicts.
9. **Never block:** no sleeps, and external calls get a context with a timeout. For long
   operations, record progress in status (for example a `Progressing` condition) and requeue.
10. **Cache reads:** `r.Get`/`r.List` read from the informer cache, which is eventually
    consistent. An object you just created may not be visible yet. Use `mgr.GetAPIReader()`
    only when a live read is truly needed.
11. **Logging:** `log.FromContext(ctx)` with key/value pairs. Record user-relevant changes as
    Kubernetes Events with the manager's event recorder.

## 5. RBAC

Permissions come from the `// +kubebuilder:rbac:groups=...,resources=...,verbs=...` markers above
`Reconcile`. Use `groups=core` for the core API group. `make manifests` regenerates
`config/rbac/role.yaml`. A `forbidden` error in the manager log almost always means a missing
marker or a missing verb. Grant the smallest set of verbs that works.

## 6. Testing

- **envtest** (`make test`) runs a real kube-apiserver and etcd **without controllers**. Garbage
  collection does not run, and Deployments create no Pods. Assert on the objects your
  reconciler writes, not on what built-in controllers would do afterwards.
- Run one spec: `go test ./internal/controller/... -run <TestSuiteFunc> -ginkgo.focus "<spec text>"`.
  Run `make setup-envtest` (or `make test`) once first so the binaries exist under `bin/k8s`.
- Wait for async results with `Eventually(...).Should(...)`, never with `time.Sleep`.
- **e2e** (`make test-e2e`) builds the image, loads it into a Kind cluster and deploys the
  manager. See the `kind-local-cluster` skill.

## 7. Running the manager

- `make install` and then `make run` run the manager on the host against the **current
  kubeconfig context**. Check that context first. This plugin's guard hook asks for
  confirmation when the context is not a local cluster.
- Webhooks need serving certificates, so test them in-cluster: `make docker-build IMG=<img>`,
  `kind load docker-image <img> --name <cluster>`, `make deploy IMG=<img>`.

## References

- The Kubebuilder Book: https://book.kubebuilder.io/
- Kubebuilder markers: https://book.kubebuilder.io/reference/markers
- Kubebuilder good practices: https://book.kubebuilder.io/reference/good-practices
- envtest: https://book.kubebuilder.io/reference/envtest
- controller-runtime API: https://pkg.go.dev/sigs.k8s.io/controller-runtime
- Kubernetes API conventions: https://github.com/kubernetes/community/blob/master/contributors/devel/sig-architecture/api-conventions.md
- Controllers: https://kubernetes.io/docs/concepts/architecture/controller/
