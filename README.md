
<!-- README.md is generated from README.Rmd. Please edit that file -->

# conch

<!-- badges: start -->

[![R-CMD-check](https://github.com/dkahle/conch/actions/workflows/R-CMD-check.yaml/badge.svg)](https://github.com/dkahle/conch/actions/workflows/R-CMD-check.yaml)
<!-- badges: end -->

Persistent zsh and bash sessions for knitr and Quarto.

knitr’s built-in `zsh` and `bash` engines start a fresh shell for every
chunk, so nothing carries over from one chunk to the next. conch
replaces them with long-lived shells, one zsh and one bash, so the
variables, functions, aliases, options and working directory that one
chunk sets up are there for the next. R code can read and set the
shells’ variables too.

## Installation

conch needs zsh or bash, or both; macOS includes both. Install the
development version from GitHub with:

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
  default is `"default"`.
- `timeout`: seconds to wait before killing a hung session. The default
  is `getOption("conch.timeout", Inf)`.
- `error`: as with knitr’s shell engines, a non-zero exit status stops
  the render unless `error: true`.
- `engine.path`: the shell to start, e.g. `/opt/homebrew/bin/bash`. The
  options `conch.zsh` and `conch.bash` set the default for every chunk.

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
  `bash_restart(NULL)` between renders.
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
- **Running chunks one at a time** in RStudio or Positron hasn’t been
  tested; conch is built for rendering.
