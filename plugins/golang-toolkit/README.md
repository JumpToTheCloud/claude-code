# golang-toolkit

Go development for Claude Code: idiomatic Go and Go testing guidance based on the official Go
documentation, automatic `gofmt` on every Go file Claude edits, and the `gopls` language server.

## Install

```shell
/plugin install golang-toolkit --marketplace JumpToTheCloud/claude-code
```

## Contents

| Component | What it does |
|---|---|
| Skill `go-best-practices` | Naming, package and interface design, errors, context, concurrency, generics, logging, modules and the toolchain. |
| Skill `go-testing` | Table-driven tests, helpers, fakes, `testing/synctest`, fuzzing, benchmarks, race detector, coverage and Ginkgo/Gomega. |
| Hook `gofmt-on-edit.sh` | After each Edit/Write of a `.go` file (outside `vendor/`), runs `gofmt -w` on it. When the file does not parse, Claude gets the error. |
| LSP server `gopls` | Go code intelligence: diagnostics, definitions, references. |

The hook uses `gofmt` and not `goimports` on purpose. `goimports` removes an import that is not
used yet, which breaks an edit done in two steps: first the import, then the code that uses it.

## Requirements

- Go, with `gofmt` on `PATH`.
- `jq`, for the hook.
- `gopls` on `PATH`, for the language server:

  ```sh
  go install golang.org/x/tools/gopls@latest
  ```

  `go install` puts it in `$(go env GOPATH)/bin` (usually `~/go/bin`). Add that directory to
  `PATH`, or Claude Code cannot start the server (`claude --debug` logs
  `LSP server gopls failed to start`).

If you already have the `gopls-lsp` plugin from the official Anthropic marketplace, disable one
of the two so `gopls` does not run twice.
