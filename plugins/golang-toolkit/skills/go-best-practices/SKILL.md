---
name: go-best-practices
description: Idiomatic Go grounded in the official Go documentation (Effective Go, Go Code Review Comments, the Google Go Style Guide) - naming, package and interface design, error handling and wrapping, context, concurrency and goroutine lifetimes, generics, logging, modules, and the vet/lint/vulnerability toolchain. Use whenever writing, reviewing or refactoring Go code (.go files, go.mod), designing a Go package or API, handling errors in Go, or when the user asks for Go best practices or a Go code review.
---

# Go best practices

## 0. Before writing

- Read `go.mod`. The `go` directive sets the language features you can use. Do not use anything
  newer: `min`/`max` builtins need Go 1.21, per-iteration loop variables and `range` over an
  int need 1.22, range-over-func iterators need 1.23, `testing.B.Loop` needs 1.24 and
  `sync.WaitGroup.Go` needs 1.25.
- Read the linter config (`.golangci.yml`) and two or three neighbouring files. The project's
  existing patterns win over this skill.
- Prefer the standard library (`slices`, `maps`, `cmp`, `errors`, `log/slog`, `context`) before
  adding a dependency.

## 1. Naming

- `MixedCaps`, never underscores. Keep initialisms in one case: `userID`, `ServeHTTP`, `URL`.
- Package names: short, lowercase, one word, no `util`, `common` or `helpers`. Avoid stutter:
  `http.Client`, not `http.HTTPClient`.
- Short, consistent receiver names (`c *Client`), never `this` or `self`.
- Getters have no `Get` prefix: `Owner()` and `SetOwner()`. One-method interfaces end in `-er`.
- The farther a name is from its declaration, the more descriptive it is: `i` in a three-line
  loop, `retryBudget` in a package-level variable.

## 2. Packages and APIs

- Accept interfaces, return concrete types. Define small interfaces where they are **used**,
  not next to the implementation, and only when there is a second implementation or a test needs one.
- Export only what callers need. Use `internal/` for code other modules must not import.
- Make the zero value useful (`var mu sync.Mutex`, `var buf bytes.Buffer`).
- Avoid package-level mutable state and `init()` with side effects. Pass dependencies
  explicitly.
- For many optional parameters, use a config struct or functional options, not a long
  parameter list.
- `context.Context` is the first parameter, named `ctx`. Never store it in a struct.

## 3. Errors

- Return `error` as the last result, and check it before using the other results.
- Handle an error once: either return it (with context) or log it, never both.
- Wrap with context: `fmt.Errorf("load config %q: %w", path, err)`. Error strings are
  lowercase with no final punctuation.
- Compare with `errors.Is` and `errors.As`, never by string or with `==` on a wrapped error.
- Expose sentinel errors (`var ErrNotFound = errors.New("not found")`) or error types only
  when callers need to tell cases apart. Combine several errors with `errors.Join`.
- Keep the happy path at the left edge: handle the error and return early, no `else` after it.
- `panic` only for programmer errors that cannot happen. Never use it for expected failures.
- Do not discard errors silently. `_ = f()` needs a comment saying why it is safe.

## 4. Context

- Pass `ctx` down every call that does I/O or can block. Long loops and blocking selects check
  `ctx.Done()`.
- Pair `context.WithTimeout` or `WithCancel` with `defer cancel()`.
- Context values are only for request-scoped data that crosses API boundaries (trace IDs),
  never for optional parameters.

## 5. Concurrency

- Every goroutine you start has a known way to stop: a cancelled `ctx`, a closed channel or
  finished work. A goroutine that cannot stop is a leak.
- The sender closes a channel, never the receiver. Choose unbuffered or a specific buffer size
  deliberately.
- For a group of goroutines that can fail, use `errgroup` (`golang.org/x/sync/errgroup`). For
  fire-and-wait use `sync.WaitGroup`, with `wg.Go(func() { ... })` from Go 1.25.
- A mutex is fine, and often clearer than channels for shared state. Keep critical sections
  short, and never copy a `sync` type after first use (`go vet` reports it).
- Run tests with `-race` whenever concurrency is involved.

## 6. Generics

Use type parameters when the same code would be written for several types (containers,
algorithms over slices or maps). Do not use them to replace an interface that describes
behaviour. Reach for `slices`, `maps` and `cmp` before writing your own generic helpers.

## 7. Logging

Use structured logging with `log/slog` and key/value pairs, or the logger the framework provides
(for example `logr` from the context in controller-runtime projects). Never use `fmt.Println`
for logs. Log at the level where the error is handled, not at every layer it passes through.

## 8. Performance, only after measuring

- Preallocate when the size is known: `make([]T, 0, n)`. Build strings with `strings.Builder`.
- Measure before optimizing: benchmarks with `for b.Loop() { ... }` (Go 1.24+) and
  `go test -bench . -benchmem`, then profile with pprof.

## 9. Modules and toolchain

- Run `go mod tidy` after changing imports. Never edit `go.sum` by hand.
- Before finishing: `go build ./...`, `go vet ./...`, the project's linter (`golangci-lint run`
  or its `make lint` target), and `govulncheck ./...` when dependencies changed.
- This plugin's hook runs `gofmt` on every Go file you edit. Fix imports yourself.

## 10. Comments

- Every exported identifier has a doc comment: a full sentence that starts with its name
  (`// Client talks to ...`). Packages have a package comment.
- Comments explain why, not what the code already says.

## References

- Effective Go: https://go.dev/doc/effective_go
- Go Code Review Comments: https://go.dev/wiki/CodeReviewComments
- Google Go Style Guide: https://google.github.io/styleguide/go/
- Go doc comments: https://go.dev/doc/comment
- Working with errors (Go 1.13): https://go.dev/blog/go1.13-errors
- Package context: https://pkg.go.dev/context
- Organizing a Go module: https://go.dev/doc/modules/layout
- Release history (feature availability per version): https://go.dev/doc/devel/release
