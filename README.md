
<!-- README.md is generated from README.Rmd. Please edit that file -->

# conch

<!-- badges: start -->

[![R-CMD-check](https://github.com/dkahle/conch/actions/workflows/R-CMD-check.yaml/badge.svg)](https://github.com/dkahle/conch/actions/workflows/R-CMD-check.yaml)
<!-- badges: end -->

Persistent zsh, bash, Mathematica and Macaulay2 sessions for knitr and
Quarto.

knitr’s built-in `zsh` and `bash` engines start a fresh shell for every
chunk, so nothing carries over from one chunk to the next. conch
replaces them with long-lived shells, one zsh and one bash, so the
variables, functions, aliases, options and working directory that one
chunk sets up are there for the next. R code can read and set the
shells’ variables too. `mathematica` chunks get the same treatment: they
share one long-lived Wolfram kernel, and their graphics become figures.
So do `macaulay2` chunks, which share one long-lived M2 and show their
results as M2 does at its prompt.

## Installation

conch needs zsh or bash, or both; macOS includes both. Mathematica
chunks need a licensed Wolfram kernel, from Mathematica or the free
Wolfram Engine. Macaulay2 chunks need
[Macaulay2](https://macaulay2.com/Downloads/), which is free (on a Mac,
`brew install macaulay2/tap/M2`). Install the development version from
GitHub with:

``` r
# install.packages("pak")
pak::pak("dkahle/conch")
```

## Usage

Load conch in a hidden setup chunk. After that, every `zsh` chunk shares
one zsh, and every `bash` chunk shares one bash:

```` markdown
```{r}
#| include: false
library(conch)
```

```{zsh}
name="conch"
cd /tmp
```

```{zsh}
print -r -- "hello from $name in $PWD"
```

```{bash}
count=1
```

```{bash}
echo "count is $count"
```
````

This README is built with conch, so here is the real thing:

``` r
library(conch)
```

``` zsh
name="conch"
shout() { print -r -- "${(U)1}!" }
cd /tmp
```

``` zsh
shout "hello from $name"
#> HELLO FROM CONCH!

pwd
#> /tmp
```

As in R chunks, each command’s output follows its code, and a command
that spans several lines (a loop, a heredoc, a line ending in `\`) stays
together. Add `results: hold` to a chunk to put all its output at the
end instead.

R can read the shell’s variables, inline as well (this shell is in
/tmp), and set them:

``` r
zsh_set(n = 3, fruits = c("apple", "fig"))

zsh_get("fruits")
#> [1] "apple" "fig"
```

``` zsh
for i in {1..$n}; do print -r -- "$i: $fruits"; done
#> 1: apple fig
#> 2: apple fig
#> 3: apple fig
```

bash chunks work the same way, in a shell of their own:

``` bash
tick() { count=$((count + 1)); echo "tick $count"; }
count=0

tick
#> tick 1
```

``` bash
tick
#> tick 2

echo "zsh's \$name is '$name' here"
#> zsh's $name is '' here
```

``` r
bash_get("count")
#> [1] "2"
```

`inst/examples/demo.qmd` is a complete example document.

## Chunk options

Alongside the usual ones (`eval`, `echo`, `include`, `collapse`,
`results: asis` or `hold`, …):

- `session`: the session to run in. Each name is its own shell; the
  default is `"default"`. In `inst/examples/netcat.qmd`, two zsh
  sessions talk through netcat.
- `timeout`: seconds to wait before killing a hung session. The default
  is `getOption("conch.timeout", Inf)`.
- `error`: as with knitr’s shell engines, a non-zero exit status stops
  the render unless `error: true`.
- `engine.path`: the shell to start, e.g. `/opt/homebrew/bin/bash`. The
  options `conch.zsh` and `conch.bash` set the default for every chunk.

## Mathematica

Every `mathematica` chunk runs in one Wolfram kernel, so definitions
carry over from chunk to chunk, and R, shell and Mathematica chunks can
share a document. Each top-level expression’s result follows its code,
as in a notebook, and a trailing `;` hides it:

```` markdown
```{mathematica}
f[x_] := x^2 + 1

f[3]

Solve[a x^2 + b x + c == 0, x]

1/0
```

```{mathematica}
#| form: output
Series[Sin[x]/x, {x, 0, 8}]
```
````

Here is the real thing:

``` mathematica
f[x_] := x^2 + 1

f[3]
(* 10 *)

Solve[a x^2 + b x + c == 0, x]
(* {{x -> (-b - Sqrt[b^2 - 4*a*c])/(2*a)}, {x -> (-b + Sqrt[b^2 - 4*a*c])/(2*a)}} *)

1/0
(* Power::infy: Infinite expression 0^(-1) encountered.
   ComplexInfinity *)
```

``` mathematica
Series[Sin[x]/x, {x, 0, 8}]
(*      2    4      6       8
       x    x      x       x          9
   1 - -- + --- - ---- + ------ + O[x]
       6    120   5040   362880 *)
```

Where an R chunk would mark output with `#>`, a Mathematica chunk writes
it as a `(* ... *)` comment, so the code and its output stay valid
Wolfram Language (`comment: ""`, Quarto’s default, leaves it bare).
Graphics become figures:

``` mathematica
Plot3D[Sin[x y], {x, 0, 3}, {y, 0, 3}]
```

<img src="man/figures/README-plot3d-1.png" alt="" width="576" />

`inst/examples/mathematica.qmd` is a complete example document.

- `form` picks how results print: `input` (the default, one line of
  InputForm, which you can paste back in), `output` (the text kernel’s
  2D layout) or `tex` (typeset as display math).
  `options(conch.mathematica.form = )` changes the default. A result
  that asks to be shown a particular way, such as `m // MatrixForm`,
  `Short[...]` or a `Grid`, shows that way in any form.
- Graphics (`Plot`, `Graphics`, `Image`, …) become figures, sized by
  `fig-width` and `fig-dpi` like R plots, in the format `fig-format`
  (`dev`) asks for, so captions and cross-references work as usual. A
  list of plots makes one figure each, and a `Grid` of plots or a
  `Manipulate` (its first frame) makes one figure.
- `Print` output and messages appear where they happen. Messages don’t
  stop the render; a syntax error or `Abort[]` does, unless
  `error: true`.
- `wolfram` chunks are the same as `mathematica` ones, under the name
  Positron and VS Code give the language, and share their kernel.
- `session`, `timeout`, `error` and `engine.path` work as for the
  shells. The option `conch.mathematica` sets the kernel to start (or
  the app it’s in); otherwise conch uses the kernel WolframScript is set
  up for, then looks for `WolframKernel` on the `PATH`, then in the
  usual install locations, Wolfram Engine’s included.

From R, `mathematica_run(code)` runs code in a session (graphics print
as `-Graphics-` there), and `mathematica_restart()` starts one over.

## Macaulay2

Every `macaulay2` chunk runs in one M2 process, so rings, ideals and
functions carry over from chunk to chunk. M2 reads each chunk as if you
typed it at its prompt, so each statement’s result follows its code the
way M2 shows it, numbered on from chunk to chunk; a later chunk can use
`o3` or `oo`, and a trailing `;` hides the value:

```` markdown
```{macaulay2}
R = QQ[x, y, z]

I = ideal(x*y, y*z, x*z)

primaryDecomposition I
```

```{macaulay2}
#| form: tex
gens gb I
```
````

Here is the real thing:

```
R = QQ[x, y, z]
-- o1 = R
-- 
-- o1 : PolynomialRing

I = ideal(x*y, y*z, x*z)
-- o2 = ideal (x*y, y*z, x*z)
-- 
-- o2 : Ideal of R

primaryDecomposition I
-- o3 = {ideal (y, x), ideal (z, x), ideal (z, y)}
-- 
-- o3 : List
```

```
gens gb I
```

``` math
\left(\!\begin{array}{ccc} y\,z&x\,z&x\,y \end{array}\!\right)
```

Where an R chunk would mark output with `#>`, a Macaulay2 chunk starts
it with `--`, M2’s comment, so the code and its output stay valid
Macaulay2 (`comment: ""`, Quarto’s default, leaves it bare).
`inst/examples/macaulay2.qmd` is a complete example document.

- `form` picks how results print: `standard` (the default, as at M2’s
  prompt), `net` (the value alone, in 2D), `string` (the value on one
  line, from `toString`) or `tex` (typeset as display math, from
  `texMath`). `options(conch.macaulay2.form = )` changes the default.
- An error stops the render, unless `error: true`; then the error
  follows the statement that failed, and the rest of the chunk shows
  without running, as M2 stops reading a file at an error. Messages give
  positions as `stdio:<line>:<column>`, counting from the top of the
  chunk.
- `m2` chunks are the same as `macaulay2` ones, and share their session.
- `session`, `timeout`, `error` and `engine.path` work as for the
  shells. The option `conch.macaulay2` sets the M2 to start; otherwise
  conch looks for `M2` on the `PATH`, then where Homebrew and
  Macaulay2’s own installers put it.

From R, `macaulay2_run(code)` runs code in a session, and
`macaulay2_restart()` starts one over.

## Sweave (`.Rnw`) documents

conch’s chunks work in LaTeX documents too, as long as knitr weaves
them; R’s own Sweave runs only R code. (In RStudio, set “Weave Rnw files
using” to knitr; a vignette needs `%\VignetteEngine{knitr::knitr}`.) A
chunk names its language with the `engine` option, and takes the others
as usual:

``` latex
<<engine='zsh'>>=
cd /tmp
@

<<engine='macaulay2', form='tex'>>=
gens gb I
@
```

knitr colors code other than R with the
[highlight](https://gitlab.com/saalen/highlight) program
(`brew install highlight`), which knows zsh and bash, but not
Mathematica or Macaulay2, whose code shows plain. Without it, knitr
prints an error for each piece of code and shows it plain;
`highlight = FALSE` on those chunks quiets that.
`inst/examples/demo.Rnw` is a complete example document.

## From R

Each function comes in a zsh and a bash flavour:

- `zsh_run(code)` and `bash_run(code)` run code in a session. They print
  the output; with `intern = TRUE` they return the lines instead.
- `zsh_get(name)` and `bash_get(name)` return a variable: scalars as
  strings, integers (and zsh’s floats) as numbers, arrays as character
  vectors, associative arrays as named ones.
- `zsh_set(...)` and `bash_set(...)` set variables. Length-one vectors
  become scalars, longer vectors arrays, named vectors associative
  arrays.
- `zsh_restart()` and `bash_restart()` start a session over.

## How it works

Each session is a shell process that conch holds open. For each chunk,
conch first asks the shell’s own parser where each command starts,
without running anything: an interactive zsh run with `-n` prints a
different prompt before a line that starts a command, and for bash,
which ignores `-n` when interactive, conch asks `bash -n` whether the
code up to each line forms whole commands. It writes the code to a
temporary file with a marker line between commands, has the session
`source` that file with stdin from `/dev/null`, and splits the output at
the markers. The markers pass `$?` and `$_` through untouched. Because
the code is sourced rather than piped into the shell, a command that
reads stdin can’t swallow the code after it, and a syntax error can’t
leave the shell waiting for more input.

## Things to know

- **No startup files.** zsh starts with `-f`, and bash with
  `--norc --noprofile` and without `BASH_ENV`, so your `.zshrc` and
  `.bashrc` don’t affect how a document renders. If you want one,
  `source` it in a hidden chunk. Environment variables such as `PATH`
  come from R.
- **bash expands aliases.** A script wouldn’t, but a session that keeps
  your aliases from chunk to chunk should use them.
- **macOS’s bash is version 3.2**, which has no associative arrays, so
  `bash_set()` can’t make one there. Point `engine.path` or
  `options(conch.bash = )` at a newer bash, such as Homebrew’s, if you
  need them.
- **Sessions last as long as the R process.** That matches how R’s own
  variables behave. `quarto render` and the RStudio buttons start a new
  R process each time, so every render starts fresh. If you render
  repeatedly from one R console, call `zsh_restart(NULL)` and
  `bash_restart(NULL)` between renders (and `mathematica_restart(NULL)`
  and `macaulay2_restart(NULL)`).
- **`exit` and `set -e` end the session.** With `set -e` on, the session
  ends at the first failing command, as a script would. So does an
  `exec` of a command that doesn’t exist, in bash. conch says so, and
  the next chunk gets a fresh shell.
- **Caching saves no time.** A cached chunk shows its saved output, but
  conch runs its code again, discarding the output, so later chunks
  still see its effects. Quarto’s `freeze` works as usual.
- **`$LINENO` counts conch’s marker lines**, so it runs ahead of the
  chunk’s own line numbers when a chunk has several commands. Messages
  use the chunk’s line numbers.
- **Output goes through pipes, not a terminal.** That means no colors,
  `ls` prints one name per line, and a program’s stdout and stderr can
  interleave differently than they would in a terminal. knitr’s built-in
  engine behaves the same way.
- **Background jobs** (`cmd &`) can print into a later chunk’s output.
- **The kernel starts with `-noinit`**, so your `init.m` doesn’t run,
  and it needs its license each time it starts. With a network license,
  the license server has to be reachable, or the chunk fails with a
  license error.
- **InputForm is long.** Objects that a notebook shows as a summary box,
  such as an `InterpolatingFunction` from `NDSolve` or a `SparseArray`,
  print as their one-line summary,
  `InterpolatingFunction[{{0., 1.}}, <>]`. Other big results print in
  full, as InputForm always does; end the line with `;`, or wrap the
  result in `Short`.
- **The first figure takes a few seconds** while the kernel starts the
  Wolfram front end, which does the drawing.
- **`Quit[]` ends the session**, as `exit` does for a shell; conch says
  so, and the next chunk gets a fresh kernel.
- **M2 starts with `-q`**, so your `init.m2` doesn’t run, and M2 doesn’t
  look for packages you installed in your home directory; load one with
  `needsPackage("Name", FileName => "<path to Name.m2>")`.
- **`exit` and `restart` end the M2 session**; conch says so, and the
  next chunk gets a fresh M2.
- **Running chunks one at a time** in RStudio or Positron hasn’t been
  tested; conch is built for rendering.
