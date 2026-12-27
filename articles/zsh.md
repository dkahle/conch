# zsh

knitr’s own `zsh` engine starts a new zsh for every chunk, so nothing
one chunk does is there for the next. With conch loaded, every `zsh`
chunk in a document runs in one long-lived zsh instead: the variables,
functions, aliases, options and working directory that one chunk sets up
are there for the chunks after it.

## Setting up

zsh comes with macOS; on Linux, install it with your package manager
(`sudo apt install zsh`). On Windows, install
[MSYS2](https://www.msys2.org) and run `pacman -S zsh` in its terminal.
conch looks for zsh on the `PATH` and then in `C:\msys64`; if yours is
somewhere else, name it, or its install folder, with `engine.path` or
`options(conch.zsh = "D:/msys64")`. The `PATH`, `~`, paths and `LANG`
there are as
[`vignette("bash", package = "conch")`](https://www.kahle.io/conch/articles/bash.md)
says for bash.

Then load conch in an R chunk at the top of the document, which
`include: false` can hide:

``` r

library(conch)
```

From there on, every `zsh` chunk runs in one shared shell. This vignette
is built that way.

## One shell for the whole document

``` zsh
name="conch"
shout() { print -r -- "${(U)1}!" }
cd /tmp
```

The next chunk finds the variable, the function and the working
directory where the first one left them:

``` zsh
shout "hello from $name"
#> HELLO FROM CONCH!

pwd
#> /tmp
```

Options and aliases carry over too:

``` zsh
setopt extended_glob
alias hi='print -r -- "hi from $name"'
```

``` zsh
hi
#> hi from conch

[[ notes.txt == ^*.png ]] && print "not a PNG"
#> not a PNG
```

## Each command’s output follows it

As in R chunks, each command’s output comes right after its code. zsh’s
own parser decides where a command ends, so one that spans several lines
(a loop, a heredoc, a line that ends in `\`) stays in one piece:

``` zsh
for n in 1 2 3; do
  print -r -- "n is $n"
done
#> n is 1
#> n is 2
#> n is 3

cat <<EOF
a heredoc
on two lines
EOF
#> a heredoc
#> on two lines

print -r -- one \
  two
#> one two
```

`results: hold` puts all of a chunk’s output after all of its code, in
one piece:

``` zsh
print first
print second
#> first
#> second
```

## Exit status and errors

As with knitr’s built-in shell engines, a chunk’s exit status, which is
that of its last command, decides whether the render goes on: a non-zero
status stops it, unless the chunk has `error: true`. Then the error
shows where it happened. Messages give line numbers within the chunk, as
`zsh -c` would:

``` zsh
print "about to fail"
#> about to fail
cd /no/such/dir
#> zsh:cd:2: no such file or directory: /no/such/dir
```

A command that fails before the last one doesn’t stop the render, just
as it doesn’t stop a script. With `set -e` on, though, the session ends
at the first command that fails, as a script would. conch says so, and
the next chunk gets a fresh shell. `exit` ends the session the same way.

## Colors

Colors that a program prints, as a terminal’s escape codes, show in web
pages, slides and PDFs. (Word, GitHub’s markdown and other formats get
the text without the codes.)

``` zsh
printf '\033[32mpassed\033[0m, \033[1;31mfailed\033[0m, \033[7minverse\033[0m\n'
```

    #> passed, failed, inverse

Most programs only print colors to a terminal, though, and a chunk isn’t
one. `colors: true` asks for them anyway:

``` zsh
printf 'apple\nfig\nkiwi\n' | grep i
```

    #> fig
    #> kiwi

It sets `FORCE_COLOR` and `CLICOLOR_FORCE`, which many programs look
for, while the chunk runs, and gives `ls`, `grep`, `diff` and `git` the
option they need. What another command reads, as in `ls | wc -l`, stays
plain. `options(conch.colors = TRUE)` in the setup chunk does this for
every zsh and bash chunk, and `colors: false` leaves it out of one. If a
program still prints no color, look for an option such as
`--color=always` in its help.

The colors are a little different from your terminal’s: conch makes each
one dark or light enough to read on a light or a dark page.

## Sessions

The `session` chunk option names the shell a chunk runs in; the default
is `"default"`. Each name is a zsh of its own, so two can run side by
side:

``` zsh
# a second zsh, which has no $name
print -r -- "name is '${name-unset}' here"
#> name is 'unset' here
```

`inst/examples/netcat.qmd`, in the installed package, has two zsh
sessions talk to each other through netcat.

## On another computer, or in a container

A session can run somewhere else. In the setup chunk, give conch the
command that starts a zsh there, one string for each word:

``` r

library(conch)
zsh_connect(c("ssh", "me@cluster", "zsh"), session = "cluster")
zsh_connect(c("docker", "run", "-i", "--rm", "my-image", "zsh"), session = "clean")
```

Chunks with `session: cluster` then run on the cluster, and those with
`session: clean` in a new container, which is gone when R exits. The
[bash
guide](https://www.kahle.io/conch/articles/bash.html#on-another-computer-or-in-a-container)
says what to know about files, passwords and lost connections; it all
holds for zsh too.

## From R

R code can read the shell’s variables and set them, so R and zsh chunks
can work together, even in the text: this shell’s `$name`, from inline R
code, is conch.

``` r

zsh_get("name")
#> [1] "conch"

zsh_set(n = 3, fruits = c("apple", "fig"))
```

``` zsh
for i in {1..$n}; do print -r -- "$i: $fruits"; done
#> 1: apple fig
#> 2: apple fig
#> 3: apple fig
```

[`zsh_get()`](https://www.kahle.io/conch/reference/zsh_get.md) returns
scalars as strings, integers and floats as numbers, arrays as character
vectors, and associative arrays as named character vectors, sorted by
key. [`zsh_set()`](https://www.kahle.io/conch/reference/zsh_set.md)
turns length-one vectors into scalars, longer ones into arrays, and
named ones into associative arrays.

``` zsh
typeset -i count=42
typeset -A ages=(ann 31 bob 27)
```

``` r

zsh_get("count")
#> [1] 42

zsh_get("ages")
#>  ann  bob 
#> "31" "27"
```

[`zsh_run()`](https://www.kahle.io/conch/reference/zsh_run.md) runs code
in a session from R. It prints the output, or with `intern = TRUE`
returns the lines, as [`system()`](https://rdrr.io/r/base/system.html)
does:

``` r

zsh_run("print -l $fruits", intern = TRUE)
#> [1] "apple" "fig"
```

[`zsh_restart()`](https://www.kahle.io/conch/reference/zsh_restart.md)
kills a session; the next chunk or call that uses it starts a fresh one.

## Chunk options

Along with knitr’s usual ones (`eval`, `echo`, `include`, `collapse`,
`results`, …), `zsh` chunks take:

- `session`: the session to run in. Each name is its own shell; the
  default is `"default"`.
- `timeout`: seconds to wait before killing a hung session. The default
  is `getOption("conch.timeout", Inf)`.
- `error`: as with knitr’s shell engines, a non-zero exit status stops
  the render unless `error: true`.
- `engine.path`: the zsh to start, such as `/opt/homebrew/bin/zsh`. It
  only matters to the chunk that starts a session.
  `options(conch.zsh = )` sets the default.
- `colors`: whether to ask programs for color, as above.
  `options(conch.colors = )` sets the default, which is `FALSE`.

## How it works

Each session is a zsh process that conch holds open. For each chunk,
conch first asks zsh’s own parser where each command starts, without
running anything: an interactive zsh run with `-n` prints a different
prompt before a line that starts a command. conch writes the code to a
temporary file with a marker line between commands, has the session
`source` that file with stdin from `/dev/null`, and splits the output at
the markers. The markers pass `$?` and `$_` through untouched. Because
the code is sourced rather than piped into the shell, a command that
reads stdin can’t swallow the code after it, and a syntax error can’t
leave the shell waiting for more input.

## Things to know

- **No startup files.** zsh starts with `-f`, so your `.zshrc` doesn’t
  affect how a document renders. If you want it, `source` it in a hidden
  chunk. Environment variables such as `PATH` come from R.
- **`$LINENO` counts conch’s marker lines**, so it runs ahead of the
  chunk’s own line numbers when a chunk has several commands. Messages
  use the chunk’s line numbers.
- **Output goes through pipes, not a terminal.** That means programs
  print colors only when asked to (see [Colors](#colors)), `ls` prints
  one name per line, and a program’s stdout and stderr can interleave
  differently than they would in a terminal. knitr’s built-in engine
  behaves the same way.
- **Background jobs** (`cmd &`) can print into a later chunk’s output.
- **Sessions last as long as the R process**, as R’s own variables do.
  `quarto render` and the RStudio buttons start a new R process each
  time, so every render starts fresh. If you render repeatedly from one
  R console, call `zsh_restart(NULL)` between renders.
- **RStudio’s Run button** runs one chunk in the same session, and shows
  all of its output below it. It needs “Chunk Output Inline” on.
  Cmd+Enter on one line runs the whole chunk; for one command, use
  [`zsh_run()`](https://www.kahle.io/conch/reference/zsh_run.md) in the
  console. Stopping a chunk ends its session. RStudio also takes out
  `#|`, `--|` and `//|`, and what follows on the line, wherever they are
  in the code.
- **In Positron, use
  [`run_chunk()`](https://www.kahle.io/conch/reference/run_chunk.md).**
  Its own “Run Cell” doesn’t know `zsh`.
  [`run_chunk()`](https://www.kahle.io/conch/reference/run_chunk.md)
  runs the chunk at the cursor in its session, and
  [`?run_chunk`](https://www.kahle.io/conch/reference/run_chunk.md)
  shows how to put it on a key.
- **Caching saves no time.** A cached chunk shows its saved output, but
  conch runs its code again, discarding the output, so later chunks
  still see its effects. Quarto’s `freeze` works as usual.
- **Don’t cache the setup chunk.** If you turn caching on for every
  chunk, give the [`library(conch)`](https://www.kahle.io/conch/) chunk
  `cache: false`. knitr skips a cached R chunk that hasn’t changed, so
  otherwise conch may not load in a later render, and `zsh` chunks fall
  back to knitr’s own engine, a new shell for each chunk.
