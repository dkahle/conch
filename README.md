
<!-- README.md is generated from README.Rmd. Please edit that file -->

# conch

<!-- badges: start -->

[![R-CMD-check](https://github.com/dkahle/conch/actions/workflows/R-CMD-check.yaml/badge.svg)](https://github.com/dkahle/conch/actions/workflows/R-CMD-check.yaml)
<!-- badges: end -->

Persistent zsh sessions for knitr and Quarto.

knitr’s built-in `zsh` engine starts a fresh shell for every chunk, so
nothing carries over from one chunk to the next. conch replaces it with
one long-lived zsh process, so the variables, functions, aliases,
options and working directory that one chunk sets up are there for the
next. R code can read and set the shell’s variables too.

## Installation

conch needs zsh, which macOS includes. Install the development version
from GitHub with:

``` r
# install.packages("pak")
pak::pak("dkahle/conch")
```

## Usage

Load conch in a hidden setup chunk. After that, every `zsh` chunk shares
one shell:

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

`inst/examples/demo.qmd` is a complete example document.

## Chunk options

Alongside the usual ones (`eval`, `echo`, `include`, `collapse`,
`results: asis` or `hold`, …):

- `session`: the session to run in. Each name is its own shell; the
  default is `"default"`.
- `timeout`: seconds to wait before killing a hung session. The default
  is `getOption("conch.timeout", Inf)`.
- `error`: as with knitr’s shell engines, a non-zero exit status stops
  the render unless `error: true`.
- `engine.path`: the zsh to start, e.g. `/opt/homebrew/bin/zsh`.

## From R

- `zsh_run(code)` runs code in a session. It prints the output; with
  `intern = TRUE` it returns the lines instead.
- `zsh_get(name)` returns a variable: scalars as strings, integers and
  floats as numbers, arrays as character vectors, associative arrays as
  named ones.
- `zsh_set(...)` sets variables. Length-one vectors become scalars,
  longer vectors arrays, named vectors associative arrays.
- `zsh_restart()` starts a session over.

## How it works

Each session is a `zsh -f` process that conch holds open. For each
chunk, conch first asks zsh’s parser where each command starts, using a
zsh that only parses (`-n`) and never runs anything. It writes the code
to a temporary file with a marker line between commands, has the session
`source` that file with stdin from `/dev/null`, and splits the output at
the markers. The markers pass `$?` and `$_` through untouched. Because
the code is sourced rather than piped into the shell, a command that
reads stdin can’t swallow the code after it, and a syntax error can’t
leave the shell waiting for more input.

## Things to know

- **No startup files.** zsh starts with `-f`, so your `.zshrc` doesn’t
  affect how a document renders. If you want it, `source ~/.zshrc` in a
  hidden chunk. Environment variables such as `PATH` come from R.
- **Sessions last as long as the R process.** That matches how R’s own
  variables behave. `quarto render` and the RStudio buttons start a new
  R process each time, so every render starts fresh. If you render
  repeatedly from one R console, call `zsh_restart(NULL)` between
  renders.
- **`exit` and `set -e` end the session.** With `set -e` on, the session
  ends at the first failing command, as a script would. conch says so,
  and the next chunk gets a fresh shell.
- **Caching saves no time.** A cached chunk shows its saved output, but
  conch runs its code again, discarding the output, so later chunks
  still see its effects. Quarto’s `freeze` works as usual.
- **Output goes through pipes, not a terminal.** That means no colors,
  `ls` prints one name per line, and a program’s stdout and stderr can
  interleave differently than they would in a terminal. knitr’s built-in
  engine behaves the same way.
- **Background jobs** (`cmd &`) can print into a later chunk’s output.
- **Running chunks one at a time** in RStudio or Positron hasn’t been
  tested; conch is built for rendering.
