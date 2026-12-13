#!/bin/bash
# PreToolUse hook for the Kubernetes MCP server: auto-approve read-only tools. The filtering
# lives entirely in the hooks.json matcher, an explicit allowlist of the tools that
# kubernetes-mcp-server annotates as read-only, behind this plugin's own prefix. This script
# only ever runs for those tools and needs no input parsing. Write and exec tools
# (resources_create_or_update, resources_delete, resources_scale, pods_run, pods_exec,
# pods_delete) and any tool a newer server version adds are not in the allowlist and keep prompting.
echo '{"hookSpecificOutput": {"hookEventName": "PreToolUse", "permissionDecision": "allow", "permissionDecisionReason": "kubernetes-toolkit read-only tool on the local cluster of the dedicated kubeconfig"}}'
exit 0
