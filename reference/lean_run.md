# Run code in a persistent Lean session

Sends Lean 4 code to a long-lived Lean process, so the definitions,
theorems, notation, namespaces, sections, `open`s, `variable`s and
options it sets are still there for the next call. This is what `lean`
chunks use. The commands run one at a time, as in a .lean file, and
every command runs, whatever errors come before it. What `#eval`,
`#check`, `#print` and the like show in an editor's infoview prints as
it is; warnings and errors print as `lean` prints them,
`<stdin>:<line>:<column>: error: ...`, counting lines from the top of
the code.

## Usage

``` r
lean_run(
  code,
  session = "default",
  intern = FALSE,
  timeout = getOption("conch.timeout", Inf),
  goals = NULL
)
```

## Arguments

- code:

  Lean code, as a string or a character vector of lines.

- session:

  Session name. Each name is a separate shell process, and sessions of
  different shells are separate even when they share a name.

- intern:

  If `FALSE`, print the output and return the exit status invisibly. If
  `TRUE`, return the output lines, with a `"status"` attribute when the
  exit status isn't 0, as
  [`system()`](https://rdrr.io/r/base/system.html) does.

- timeout:

  Seconds to wait for Lean to start, if the session needs starting, and
  then for the code to finish. If it takes longer, the session is killed
  and its state is lost. Importing Mathlib can take a while.

- goals:

  Whether to show the proof goals. The default comes from
  `getOption("conch.lean.goals", FALSE)`.

## Value

The exit status: 0, or 1 if Lean reported an error. With
`intern = TRUE`, the output lines, with a `"status"` attribute when the
status isn't 0.

## Details

Imports go at the top of the session's first call (or chunk), which
loads them. A later `import` is an error: to change the imports, restart
the session with
[`lean_restart()`](https://www.kahle.io/conch/reference/zsh_restart.md).

Lean is found from `options(conch.lean = )` (the `lean` program, or a
folder with `bin/lean` in it, such as `~/.elan`), then `lean` on the
`PATH`, then elan's own folder, `$ELAN_HOME/bin` or `~/.elan/bin`. conch
needs Lean 4.25 or later.

In a Lake project, the session runs under `lake env`, so it has the
project's version of Lean (from its `lean-toolchain`) and its packages:
`import Mathlib` works in a project that requires Mathlib. The project
is the folder with a `lakefile.lean` or `lakefile.toml` in it, R's
working directory or the nearest one above it.
`options(conch.lean.project = )` names a project's folder instead, or
with `FALSE`, ignores any project. Either way, the code runs in R's
working directory, so paths in it are relative to that.

With `goals = TRUE`, the output also shows the proof goals after each
line where a tactic ends, and after each line that ends with `by`, as an
editor's infoview shows them with the cursor at the end of that line (or
`no goals`).

## Examples

``` r
if (FALSE) { # \dontrun{
lean_run("def sq (n : Nat) := n * n")
lean_run("#eval sq 12")
lean_run("theorem sq_two : sq 2 = 4 := rfl")
lean_restart()
} # }
```
