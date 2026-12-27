# bash

knitr’s own `bash` engine starts a new bash for every chunk, so nothing
one chunk does is there for the next. With conch loaded, every `bash`
chunk in a document runs in one long-lived bash instead: the variables,
functions, aliases, options and working directory that one chunk sets up
are there for the chunks after it. (`zsh` chunks get the same treatment,
in a zsh of their own; see
[`vignette("zsh", package = "conch")`](https://www.kahle.io/conch/articles/zsh.md).)

## Setting up

bash comes with macOS and Linux; on Windows, conch uses the one that
comes with Git for Windows (see [On Windows](#on-windows)). Load conch
in an R chunk at the top of the document, which `include: false` can
hide:

``` r

library(conch)
```

From there on, every `bash` chunk runs in one shared shell. This
vignette is built that way.

## One shell for the whole document

``` bash
greeting="hello"
tick() { count=$((count + 1)); echo "tick $count"; }
count=0
cd /tmp
```

The next chunk finds the variables, the function and the working
directory where the first one left them:

``` bash
tick
#> tick 1

tick
#> tick 2

echo "$greeting; the count is $count"
#> hello; the count is 2

pwd
#> /tmp
```

Arrays and aliases carry over too. conch turns on `expand_aliases`,
which a script would leave off, so a session that keeps your aliases
from chunk to chunk can use them:

``` bash
fruits=(apple fig kiwi)
alias count_fruits='echo "${#fruits[@]} fruits"'
```

``` bash
count_fruits
#> 3 fruits

echo "the second is ${fruits[1]}"
#> the second is fig
```

## Each command’s output follows it

As in R chunks, each command’s output comes right after its code. bash’s
own parser decides where a command ends, so one that spans several lines
(a loop, a heredoc, a line that ends in `\`) stays in one piece:

``` bash
for n in 1 2 3; do
  echo "n is $n"
done
#> n is 1
#> n is 2
#> n is 3

cat <<EOF
a heredoc
on two lines
EOF
#> bash: line 5: cannot create temp file for here document: Operation not permitted

echo one \
  two
#> one two
```

`results: hold` puts all of a chunk’s output after all of its code, in
one piece:

``` bash
echo first
echo second
#> first
#> second
```

## Exit status and errors

As with knitr’s built-in shell engines, a chunk’s exit status, which is
that of its last command, decides whether the render goes on: a non-zero
status stops it, unless the chunk has `error: true`. Then the error
shows where it happened. Messages give line numbers within the chunk, as
`bash -c` would:

``` bash
echo "about to fail"
#> about to fail
cd /no/such/dir
#> bash: line 2: cd: /no/such/dir: No such file or directory
```

A command that fails before the last one doesn’t stop the render, just
as it doesn’t stop a script. With `set -e` on, though, the session ends
at the first command that fails, as a script would; so does an `exec` of
a command that doesn’t exist. conch says so, and the next chunk gets a
fresh shell. `exit` ends the session the same way.

## Colors

Colors that a program prints, as a terminal’s escape codes, show in web
pages, slides and PDFs. (Word, GitHub’s markdown and other formats get
the text without the codes.)

``` bash
printf '\033[32mpassed\033[0m, \033[1;31mfailed\033[0m, \033[7minverse\033[0m\n'
```

    #> passed, failed, inverse

Most programs only print colors to a terminal, though, and a chunk isn’t
one. `colors: true` asks for them anyway:

``` bash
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
is `"default"`. Each name is a bash of its own, so two can run side by
side:

``` bash
# a second bash, which has no $greeting
echo "greeting is '${greeting-unset}' here"
#> greeting is 'unset' here
```

## On another computer, or in a container

A session can run somewhere else. In the setup chunk, give conch the
command that starts a bash there, one string for each word:

``` r

library(conch)
bash_connect(c("ssh", "me@cluster", "bash"), session = "cluster")
bash_connect(c("docker", "run", "-i", "--rm", "debian", "bash"), session = "clean")
```

Chunks with `session: cluster` then run on the cluster, and those with
`session: clean` in a new container, which is gone when R exits. Without
`session`,
[`bash_connect()`](https://www.kahle.io/conch/reference/bash_connect.md)
moves the bash that chunks use by default. State, output, errors,
`timeout`,
[`bash_get()`](https://www.kahle.io/conch/reference/zsh_get.md) and
[`bash_set()`](https://www.kahle.io/conch/reference/zsh_set.md) work as
they do here. Only bash has to be on the other side.

- **Files.** The chunks see that place’s files, not your document’s. The
  session starts in your home folder there, or in the container’s
  working folder. To show a container the document’s folder, add
  `"-v", paste0(getwd(), ":/work"), "-w", "/work"` after `"run"`.
- **Environment.** Variables such as `PATH` are that place’s, not R’s.
  Many containers set no `LANG`, so `${#x}` counts bytes there;
  `export LANG=C.UTF-8` in the first chunk changes that.
- **Passwords.** Nobody can answer a question while a document renders,
  so ssh has to get in without one: use a key, with `ssh-agent` if it
  has a passphrase, and connect once in a terminal to accept the host
  key.
  [`?bash_connect`](https://www.kahle.io/conch/reference/bash_connect.md)
  says what to do where a cluster always asks for a code.
- **Lost connections** stop the render, and end what the chunk was
  running there. Submit work that takes hours to the cluster’s queue,
  and have the document read its results.
- **Privacy.** The names of hosts, users and images stay out of the
  rendered document, unless a chunk shows or prints them. What ssh or
  docker says about a problem goes to the console only.
- **Recordings.** A `vhs` chunk can’t show such a session.

This has been tested with Docker, but not yet with a real ssh server.

## From R

R code can read the shell’s variables and set them, so R and bash chunks
can work together, even in the text: the count, from inline R code, is
2.

``` r

bash_get("fruits")
#> [1] "apple" "fig"   "kiwi"

bash_set(n = 3, colors = c("red", "green"))
```

``` bash
for ((i = 1; i <= n; i++)); do echo "$i: ${colors[*]}"; done
#> 1: red green
#> 2: red green
#> 3: red green
```

[`bash_get()`](https://www.kahle.io/conch/reference/zsh_get.md) returns
scalars as strings, integer variables (`declare -i`) and integer arrays
as numbers, arrays as character vectors, and associative arrays as named
character vectors, sorted by key.
[`bash_set()`](https://www.kahle.io/conch/reference/zsh_set.md) turns
length-one vectors into scalars, longer ones into arrays, and named ones
into associative arrays, which bash has from version 4 on.

``` bash
declare -i total=12
```

``` r

bash_get("total")
#> [1] 12
```

[`bash_run()`](https://www.kahle.io/conch/reference/zsh_run.md) runs
code in a session from R. It prints the output, or with `intern = TRUE`
returns the lines, as [`system()`](https://rdrr.io/r/base/system.html)
does:

``` r

bash_run('printf "%s\\n" "${fruits[@]}"', intern = TRUE)
#> [1] "apple" "fig"   "kiwi"
```

[`bash_restart()`](https://www.kahle.io/conch/reference/zsh_restart.md)
kills a session; the next chunk or call that uses it starts a fresh one.

## Which bash

macOS’s own bash is version 3.2, from 2007, which has no associative
arrays (`declare -A`), so
[`bash_set()`](https://www.kahle.io/conch/reference/zsh_set.md) can’t
make one there. To use a newer bash, such as Homebrew’s, point a chunk’s
`engine.path` at it, or set it for every chunk with
`options(conch.bash = "/opt/homebrew/bin/bash")` in the setup chunk.
Only the chunk that starts a session uses it.

## On Windows

Windows has no bash of its own, but [Git for
Windows](https://gitforwindows.org) comes with one, and so does Rtools.
conch looks for Git’s first, then for a bash on the `PATH`, then for
Rtools’s. If yours is somewhere else, name it, or its install folder,
with `engine.path` or `options(conch.bash = "D:/Git")`. The bash of WSL,
the Windows Subsystem for Linux, won’t do: it runs in a virtual machine,
where Windows’s files have other names.

As in Git Bash, bash’s own programs come first on the `PATH`, so `find`
and `sort` are the Unix ones, and `~` is your user folder,
`C:\Users\you`. (R’s own `~` is your Documents folder.) Paths work both
ways, as `/c/Users/you` or `C:/Users/you`; use forward slashes, since a
backslash quotes the character after it. A path that a bash chunk hands
to R has to be of the second kind, which `cygpath -m` gives:
`cygpath -m "$PWD"`.

Windows sets no `LANG`, so conch sets it to `C.UTF-8` in the bash it
starts, unless you’ve set one. `${#x}` then counts characters, not
bytes, and `sort` puts capitals before small letters, on any machine.

## Chunk options

Along with knitr’s usual ones (`eval`, `echo`, `include`, `collapse`,
`results`, …), `bash` chunks take:

- `session`: the session to run in. Each name is its own shell; the
  default is `"default"`.
- `timeout`: seconds to wait before killing a hung session. The default
  is `getOption("conch.timeout", Inf)`.
- `error`: as with knitr’s shell engines, a non-zero exit status stops
  the render unless `error: true`.
- `engine.path`: the bash to start, as above. `options(conch.bash = )`
  sets the default.
- `colors`: whether to ask programs for color, as above.
  `options(conch.colors = )` sets the default, which is `FALSE`.

## How it works

Each session is a bash process that conch holds open. For each chunk,
conch first asks bash’s own parser where each command starts, without
running anything. An interactive bash can’t be told only to parse, so
conch has one that isn’t interactive parse the code up to each line, to
see whether it forms whole commands. conch writes the code to a
temporary file with a marker line between commands, has the session
`source` that file with stdin from `/dev/null`, and splits the output at
the markers. The markers pass `$?` and `$_` through untouched. Because
the code is sourced rather than piped into the shell, a command that
reads stdin can’t swallow the code after it, and a syntax error can’t
leave the shell waiting for more input.

## Things to know

- **No startup files.** bash starts with `--norc --noprofile`, and
  without `BASH_ENV`, so your `.bashrc` doesn’t affect how a document
  renders. If you want it, `source` it in a hidden chunk. Environment
  variables such as `PATH` come from R.
- **bash expands aliases.** A script wouldn’t, but a session that keeps
  your aliases from chunk to chunk should use them.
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
  R console, call `bash_restart(NULL)` between renders.
- **RStudio’s Run button** runs one chunk in the same session, and shows
  all of its output below it. It needs “Chunk Output Inline” on.
  Cmd+Enter on one line runs the whole chunk; for one command, use
  [`bash_run()`](https://www.kahle.io/conch/reference/zsh_run.md) in the
  console. Stopping a chunk ends its session. RStudio also takes out
  `#|`, `--|` and `//|`, and what follows on the line, wherever they are
  in the code.
- **In Positron, use
  [`run_chunk()`](https://www.kahle.io/conch/reference/run_chunk.md).**
  Its own “Run Cell” sends `bash` chunks to a terminal.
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
  otherwise conch may not load in a later render, and `bash` chunks fall
  back to knitr’s own engine, a new shell for each chunk.
