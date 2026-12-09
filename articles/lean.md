# Lean

knitr has no Lean engine of its own. With conch loaded, every `lean`
chunk in a document runs in one long-lived Lean 4 process: the
definitions, theorems and notation one chunk makes are there for the
chunks after it. Lean elaborates each chunk’s commands one at a time, as
it does a `.lean` file, and what each command shows follows its code:
what `#eval` and `#check` print, and any warnings and errors, as an
editor’s infoview shows them.

## Setting up

[Lean](https://lean-lang.org/install/) is free. Install it with elan,
Lean’s installer and version manager:

``` sh
curl -sSfL https://raw.githubusercontent.com/leanprover/elan/master/elan-init.sh | sh
```

conch needs Lean 4.25 or later. Then load conch in an R chunk at the top
of the document, which `include: false` can hide:

``` r

library(conch)
```

From there on, every `lean` chunk runs in one shared Lean. This vignette
is built that way.

## One Lean for the whole document

``` lean
def sq (n : Nat) : Nat := n * n

#eval sq 12
-- 144

#check sq
-- sq (n : Nat) : Nat
```

A later chunk can use what an earlier one defined:

``` lean
theorem sq_two : sq 2 = 4 := rfl

#print axioms sq_two
-- 'sq_two' does not depend on any axioms
```

Namespaces, sections, `open`, `variable`, `set_option` and notation
carry over too, as in one long `.lean` file:

``` lean
namespace Geometry

structure Point where
  x : Int
  y : Int
deriving Repr

instance : Add Point := ⟨fun p q => ⟨p.x + q.x, p.y + q.y⟩⟩

end Geometry
```

``` lean
open Geometry in
#eval (⟨1, 2⟩ + ⟨3, 4⟩ : Point)
-- { x := 4, y := 6 }
```

Where an R chunk would mark output with `#>`, a `lean` chunk starts it
with `--`, Lean’s comment, as above, so the code and its output stay
valid Lean. With `comment: ""` (Quarto’s default), output appears as it
is.

## Proofs and their goals

`trace_state` shows the goals at that point in a proof. With
`goals: true`, a chunk shows them after every line where a tactic ends,
and after every line that ends with `by`, as an editor’s infoview shows
them with the cursor at the end of that line:

``` lean
theorem and_swap (p q : Prop) (hp : p) (hq : q) : q ∧ p := by
-- p q : Prop
-- hp : p
-- hq : q
-- ⊢ q ∧ p
  constructor
-- case left
-- p q : Prop
-- hp : p
-- hq : q
-- ⊢ q
-- 
-- case right
-- p q : Prop
-- hp : p
-- hq : q
-- ⊢ p
  · exact hq
-- no goals
  · exact hp
-- no goals
```

`options(conch.lean.goals = TRUE)` in the setup chunk makes that the
default for every chunk.

## Errors

As in a `.lean` file, every command runs, whatever errors come before
it, and each error follows the command it’s about. A chunk with an error
stops the render unless the chunk has `error: true`. Messages give
positions as `<stdin>:<line>:<column>`, counting lines from the top of
the chunk.

``` lean
example : sq 2 = 5 := by decide
-- <stdin>:1:25: error: Tactic `decide` proved that the proposition
--   sq 2 = 5
-- is false

#eval sq 3
-- 9
```

A warning, such as for a `sorry`, doesn’t stop anything:

``` lean
theorem later : sq 3 = 9 := sorry
-- <stdin>:1:8: warning: declaration uses `sorry`
```

## Imports and Mathlib

Imports go at the top of the first `lean` chunk, which loads them for
the whole session. A later chunk can’t add any; to change them, restart
the session (see below).

Packages such as Mathlib come from a Lake project. When the document is
in one (a folder with a `lakefile.lean` or `lakefile.toml`, R’s working
directory or one above it), conch starts Lean with the project’s version
of Lean and its packages, as `lake env` does, so a first chunk can say

``` lean
import Mathlib

example (a b : ℝ) : (a + b)^2 = a^2 + 2*a*b + b^2 := by ring
```

`options(conch.lean.project = "~/math")` names a project’s folder
instead, and `FALSE` ignores any project. The project’s packages have to
be built: for Mathlib, `lake exe cache get` in the project’s folder
downloads it built. Importing Mathlib takes a while, and each session
does it for itself.

## `lean4` chunks

`lean4` chunks are the same as `lean` ones, and they share their
session:

``` lean4
#eval sq 4
-- 16
```

## From R

[`lean_run()`](https://www.kahle.io/conch/reference/lean_run.md) runs
code in a session from R. It prints the output, or with `intern = TRUE`
returns the lines. It takes `goals` too.

``` r

lean_run("#eval sq 5")
#> 25

lean_run("#check @sq_two", intern = TRUE)
#> [1] "sq_two : sq 2 = 4"
```

[`lean_restart()`](https://www.kahle.io/conch/reference/zsh_restart.md)
kills a session; the next chunk or call that uses it starts a fresh
Lean.

## Finding Lean

conch starts the `lean` that `options(conch.lean = )` names (the
program, or a folder with `bin/lean` in it). Otherwise it looks for
`lean` on the `PATH`, then in elan’s folder, `~/.elan/bin` (or
`$ELAN_HOME/bin`), which an R started from the Dock may not have on its
`PATH`. A chunk’s `engine.path` does the same for the chunk that starts
a session. In a Lake project, conch runs the `lake` next to that `lean`.

## Chunk options

Along with knitr’s usual ones (`eval`, `echo`, `include`, `collapse`,
`results`, …), `lean` chunks take:

- `goals`: whether to show the proof goals, as above.
- `session`: the session to run in. Each name is its own Lean; the
  default is `"default"`.
- `timeout`: seconds to wait before killing a hung Lean. The default is
  `getOption("conch.timeout", Inf)`.
- `error`: whether an error lets the render go on.
- `engine.path`: the `lean` to start, as above.

Chunk options go on lines that start with `#|`, as in the chunks above.

## Colored code

Pandoc, which colors the code in R Markdown and Quarto documents, has no
grammar for Lean, so `lean` chunks show without colors unless you give
it one. conch comes with one, and
[`lean_syntax()`](https://www.kahle.io/conch/reference/lean_syntax.md)
gives its path. In R Markdown, pass it to pandoc in the output format’s
options, as this vignette does:

``` yaml
output:
  html_document:
    pandoc_args: !expr c("--syntax-definition", conch::lean_syntax())
```

Quarto’s options can’t run R, so copy the file next to the document
once, with `file.copy(conch::lean_syntax(), ".")`, and name it there:

``` yaml
syntax-definitions:
  - lean.xml
```

The output conch puts in a chunk starts with `--`, so it’s colored as a
comment.

## How it works

Each session is a Lean process that conch starts and holds open, running
a small Lean program of conch’s own (`lean --run`, or
`lake env lean --run` in a project). For each chunk, conch writes the
code to a temporary file, and the program parses and elaborates its
commands one by one with Lean’s own frontend, in the environment the
earlier chunks built, and prints each command’s messages with a marker
before it. conch splits the output at the markers, leaving each
command’s output after its code.

## Things to know

- **Each session imports its own packages**, so a second session that
  imports Mathlib waits for it again.
- **A Lake project’s `leanOptions` don’t apply.** Lake passes a
  lakefile’s options (such as `autoImplicit = false`) to the files it
  builds, but conch runs code itself; use `set_option` in a chunk
  instead.
- **`IO.Process.exit` ends the session**; conch says so, and the next
  chunk gets a fresh Lean.
- **Sessions last as long as the R process**, as R’s own variables do.
  `quarto render` and the RStudio buttons start a new R process each
  time, so every render starts fresh. If you render repeatedly from one
  R console, call `lean_restart(NULL)` between renders.
- **Caching saves no time.** A cached chunk shows its saved output, but
  conch runs its code again, discarding the output, so later chunks
  still see its effects. Quarto’s `freeze` works as usual.
- **Don’t cache the setup chunk.** If you turn caching on for every
  chunk, give the [`library(conch)`](https://www.kahle.io/conch/) chunk
  `cache: false`. knitr skips a cached R chunk that hasn’t changed, so
  otherwise conch may not load in a later render, and `lean` chunks
  don’t run.
