---
name: go-testing
description: Writing and running tests in Go - table-driven tests with subtests, t.Helper, t.Cleanup, t.TempDir, t.Context, testdata and golden files, fakes instead of mocks, testing/synctest for time and concurrency, fuzzing, benchmarks, the race detector, coverage, and Ginkgo/Gomega suites when the project uses them. Use whenever writing or fixing *_test.go files, running a single Go test, debugging a flaky Go test, or adding test coverage to a Go project. For the test-first workflow itself, combine it with software-toolkit's tdd skill when that plugin is installed.
---

# Go testing

## 0. Read the project first

- Which framework: the standard `testing` package, or Ginkgo/Gomega (look for `RunSpecs` and
  `*_suite_test.go` files).
- How the project runs tests: its `make test` target may set environment variables (for example
  `KUBEBUILDER_ASSETS` for envtest), build tags or exclusions. Use that target, or reproduce
  its environment when running a single test.
- Existing helpers and fakes, so you do not write a second copy.

## 1. Running tests

```sh
go test ./...                                   # everything
go test ./pkg/parser -run '^TestParse$' -v      # one test
go test ./pkg/parser -run '^TestParse$/^empty_input$'   # one subtest: spaces become _
go test ./... -count=1                          # bypass the test cache
go test ./... -race                             # race detector
go test ./... -shuffle=on                       # catch order dependencies
go test ./... -coverprofile=cover.out && go tool cover -func=cover.out
```

Ginkgo suites run through `go test` too:
`go test ./pkg/x -run TestSuiteFunc -ginkgo.focus "spec text" -ginkgo.v`.

## 2. How to write them

- **Table-driven with subtests:** a slice of named cases and `t.Run(tc.name, ...)`. Name the
  cases after behaviour (`"empty input returns error"`), not `"case 1"`.
- **Failure messages** say what was called, what came back and what was expected:
  `t.Errorf("Parse(%q) = %v, want %v", in, got, want)`. Use `got` and `want`. For structs, print a diff
  (`cmp.Diff` from `github.com/google/go-cmp` if the module already uses it).
- `t.Errorf` to keep checking, `t.Fatalf` only when continuing makes no sense.
- Helpers call `t.Helper()` and clean up with `t.Cleanup`. Use `t.TempDir()` for files,
  `t.Setenv` for environment variables (not allowed in parallel tests), and `t.Context()`
  (Go 1.24+) for a context cancelled when the test ends.
- `t.Parallel()` only for tests with no shared state. With `go 1.22` or later in `go.mod` the loop
  variable is a new variable on each iteration, so the old `tc := tc` is unnecessary.
- **Black-box first:** put tests in package `foo_test` and test through the public API. Use
  internal tests (`package foo`) only for what cannot be reached from outside.
- Fixtures go in `testdata/`, which the go tool ignores. For large expected outputs use golden
  files, refreshed by an `-update` flag the test defines.

## 3. Dependencies: real over fake over mock

1. The real thing when it is fast and local: `httptest.Server`, an in-memory implementation,
   envtest for a Kubernetes API.
2. A small hand-written fake behind an interface defined by the consumer.
3. A mocking framework only if the project already uses one. Mocks that assert call sequences
   break on every refactor.

## 4. Time and concurrency

- Never `time.Sleep` to wait for something. Synchronize with channels or `sync.WaitGroup`, or
  use `Eventually` in Gomega.
- For code that depends on timers or goroutine scheduling, use `testing/synctest` (generally
  available since Go 1.25). Time inside the bubble is virtual and the tests are deterministic.
- Hunt flaky tests with `go test -run '^TestX$' -count=100 -race -shuffle=on`. The usual causes
  are shared state, real time, map order and fixed ports.

## 5. Fuzzing, benchmarks, examples

- Fuzz parsers and decoders: `func FuzzParse(f *testing.F)`, seeded with `f.Add(...)`, run with
  `go test -run '^$' -fuzz '^FuzzParse$' -fuzztime 30s`. Failing inputs are saved under
  `testdata/fuzz/` and become regression tests. Commit them.
- Benchmarks: `func BenchmarkX(b *testing.B) { for b.Loop() { ... } }` (Go 1.24+), run with
  `go test -run '^$' -bench . -benchmem`. Compare before and after with `benchstat`.
- `ExampleFoo` functions with an `// Output:` comment are documentation that is also tested.

## References

- Add a test (tutorial): https://go.dev/doc/tutorial/add-a-test
- Package testing: https://pkg.go.dev/testing
- Table-driven tests: https://go.dev/wiki/TableDrivenTests
- Package testing/synctest: https://pkg.go.dev/testing/synctest
- Go fuzzing: https://go.dev/doc/security/fuzz/
- Ginkgo: https://onsi.github.io/ginkgo/
- Go Code Review Comments, useful test failures: https://go.dev/wiki/CodeReviewComments
