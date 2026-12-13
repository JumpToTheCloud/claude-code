#!/bin/bash
# PreToolUse hook for Bash: ask before a command reaches a Kubernetes context that is not a
# local cluster. A developer kubeconfig usually holds real clusters next to the local one, and
# kubectl, helm, clusterctl and the kubebuilder make targets act on whatever context is current.
#
# The command is split into segments (;, &&, ||, |, newlines). A segment is checked when it runs
# kubectl, helm or clusterctl, or a make target that talks to the cluster (install, uninstall,
# deploy, undeploy, run, test-e2e). Its target context is, in order: the context named by
# `kubectl config use-context X`, by --context / --kube-context, a context switched to by an
# earlier use-context in the same command, or the current-context of the kubeconfig in use
# (inline KUBECONFIG=, --kubeconfig, $KUBECONFIG, ~/.kube/config). Purely local subcommands
# (kubectl config/kustomize/completion, kubectl version --client, helm template/lint/repo/...)
# are skipped.
#
# It never denies. When a target is not local, or cannot be determined, the call becomes a
# permission prompt ("ask") that names the context. Local contexts produce no output, so the
# normal permission flow decides. Override what counts as local with an extended regex in
# KUBERNETES_TOOLKIT_LOCAL_CONTEXTS.

local_re="${KUBERNETES_TOOLKIT_LOCAL_CONTEXTS:-^(kind-.+|k3d-.+|minikube|docker-desktop|orbstack|rancher-desktop)$}"

json_escape() { printf '%s' "$1" | sed -e 's/\\/\\\\/g' -e 's/"/\\"/g'; }

ask() {
  printf '{"hookSpecificOutput": {"hookEventName": "PreToolUse", "permissionDecision": "ask", "permissionDecisionReason": "%s"}}\n' \
    "$(json_escape "kubernetes-toolkit: $1")"
  exit 0
}

input=$(cat)

# Fast path, no parsing: most Bash calls mention none of these words.
case "$input" in
  *kubectl*|*helm*|*clusterctl*|*make*) ;;
  *) exit 0 ;;
esac

command -v jq >/dev/null 2>&1 ||
  ask "jq is not installed, so the Kubernetes context this command targets could not be checked"

cmd=$(printf '%s' "$input" | jq -r '.tool_input.command // empty')
[ -n "$cmd" ] || exit 0

tool_re='(^|[^[:alnum:]_.-])(kubectl|helm|clusterctl)([^[:alnum:]_-]|$)'
make_re='(^|[^[:alnum:]_.-])make([[:space:]].*)?[[:space:]](install|uninstall|deploy|undeploy|run|test-e2e)([[:space:]]|$)'
use_re='kubectl([[:space:]]+[^[:space:]]+)*[[:space:]]+config[[:space:]]+use-context[[:space:]]+([^[:space:]]+)'
local_cmd_re='(kubectl[[:space:]]+(config|kustomize|completion)([[:space:]]|$))|(kubectl[[:space:]]+version([[:space:]].*)?--client)|(helm[[:space:]]+(template|lint|package|repo|dependency|dep|create|version|show|search|completion|env|plugin)([[:space:]]|$))'
ctx_flag_re='--(kube-)?context(=|[[:space:]]+)([^[:space:]]+)'
kc_flag_re='--kubeconfig(=|[[:space:]]+)([^[:space:]]+)'
kc_env_re='(^|[[:space:]])KUBECONFIG=([^[:space:]]+)'

unquote() { printf '%s' "$1" | tr -d "\"'"; }

# current_context <colon-separated kubeconfig paths>: the first current-context set, as
# client-go merges them.
current_context() {
  local IFS=: f c
  for f in $1; do
    f="${f/#\~/$HOME}"
    [ -f "$f" ] || continue
    c=$(sed -n -E 's/^current-context:[[:space:]]*["'\'']?([^"'\'']*)["'\'']?[[:space:]]*$/\1/p' "$f" | head -n 1)
    if [ -n "$c" ]; then printf '%s' "$c"; return; fi
  done
}

check() {
  [ -n "$1" ] || ask "could not determine the Kubernetes context this command targets"
  [[ "$1" =~ $local_re ]] || ask "this command targets the Kubernetes context '$1', which is not a local cluster"
}

segments=$(printf '%s\n' "$cmd" | awk '{ gsub(/&&|\|\||;|\|/, "\n"); print }')
switched=""

while IFS= read -r seg; do
  [[ "$seg" =~ $tool_re || "$seg" =~ $make_re ]] || continue

  if [[ "$seg" =~ $use_re ]]; then
    target=$(unquote "${BASH_REMATCH[2]}")
    check "$target"
    [[ "$seg" =~ $kc_flag_re || "$seg" =~ $kc_env_re ]] || switched="$target"
    continue
  fi

  [[ "$seg" =~ $local_cmd_re ]] && continue

  if [[ "$seg" =~ $ctx_flag_re ]]; then
    check "$(unquote "${BASH_REMATCH[3]}")"
    continue
  fi

  kubeconfig=""
  if [[ "$seg" =~ $kc_flag_re ]]; then
    kubeconfig=$(unquote "${BASH_REMATCH[2]}")
  elif [[ "$seg" =~ $kc_env_re ]]; then
    kubeconfig=$(unquote "${BASH_REMATCH[2]}")
  fi

  if [ -z "$kubeconfig" ] && [ -n "$switched" ]; then
    check "$switched"
  else
    check "$(current_context "${kubeconfig:-${KUBECONFIG:-$HOME/.kube/config}}")"
  fi
done <<< "$segments"

exit 0
