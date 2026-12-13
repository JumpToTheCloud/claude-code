#!/bin/bash
# PostToolUse hook for Edit/Write: format the edited Go file with gofmt.
#
# gofmt only, on purpose: goimports also removes imports that are not used yet, which breaks
# edits made in steps (add the import first, use it in the next edit). Missing or unused
# imports are left to the compiler and the linter.
#
# Silent on success. When gofmt cannot parse the file it exits 2 with the error on stderr,
# which Claude Code shows to Claude. Files under vendor/ and non-Go files are skipped. Without
# gofmt or jq the hook does nothing.

input=$(cat)
case "$input" in
  *.go*) ;;
  *) exit 0 ;;
esac

command -v jq >/dev/null 2>&1 || exit 0
command -v gofmt >/dev/null 2>&1 || exit 0

file=$(printf '%s' "$input" | jq -r '.tool_input.file_path // empty')
case "$file" in
  *.go) ;;
  *) exit 0 ;;
esac
case "$file" in
  */vendor/*) exit 0 ;;
esac
[ -f "$file" ] || exit 0

if ! out=$(gofmt -l -w "$file" 2>&1); then
  echo "gofmt could not parse $file, so it was not formatted. Fix the syntax unless the file is mid-way through an edit:" >&2
  echo "$out" >&2
  exit 2
fi
exit 0
