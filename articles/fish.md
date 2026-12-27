# fish

knitr has no `fish` engine of its own. With conch loaded, every `fish`
chunk in a document runs in one long-lived fish: the variables,
functions, aliases and working directory that one chunk sets up are
there for the chunks after it. (`zsh` and `bash` chunks work the same
way, each in a shell of their own; see
[`vignette("zsh", package = "conch")`](https://www.kahle.io/conch/articles/zsh.md)
and
[`vignette("bash", package = "conch")`](https://www.kahle.io/conch/articles/bash.md).)

## Setting up

[fish](https://fishshell.com) is free. On a Mac, install it with
Homebrew (`brew install fish`); on Debian or Ubuntu,
`sudo apt install fish`. conch can’t run it on Windows yet. Then load
conch in an R chunk at the top of the document, which `include: false`
can hide:

``` r

library(conch)
```

From there on, every `fish` chunk runs in one shared shell. This
vignette is built that way.

## One shell for the whole document

``` fish
set greeting hello
set count 0
function tick
    set count (math $count + 1)
    echo "tick $count"
end
cd /tmp
```

The next chunk finds the variables, the function and the working
directory where the first one left them:

``` fish
tick
#> tick 1

tick
#> tick 2

echo "$greeting; the count is $count"
#> hello; the count is 2

pwd
#> /tmp
```

Lists and aliases carry over too:

``` fish
set fruits apple fig kiwi
alias count_fruits 'echo (count $fruits) fruits'
```

``` fish
count_fruits
#> 3 fruits

echo "the second is $fruits[2]"
#> the second is fig
```

## Each command’s output follows it

As in R chunks, each command’s output comes right after its code. fish’s
own parser decides where a command ends, so one that spans several lines
(a loop, a function, a string, a line that ends in `\`) stays in one
piece:

``` fish
for n in 1 2 3
    echo "n is $n"
end
#> n is 1
#> n is 2
#> n is 3

echo one \
    two
#> one two

false | true
echo $pipestatus
#> 1 0
```

(A command that asks for `$pipestatus` stays with the pipeline it asks
about.)

`results: hold` puts all of a chunk’s output after all of its code, in
one piece:

``` fish
echo first
echo second
#> first
#> second
```

## Exit status and errors

As in knitr’s shell engines, a chunk’s exit status, which is that of its
last command, decides whether the render goes on: a non-zero status
stops it, unless the chunk has `error: true`. Then the error shows where
it happened. Messages give line numbers within the chunk, also for a
function from an earlier one:

``` fish
echo "about to fail"
#> about to fail
cd /no/such/dir
#> cd: The directory '/no/such/dir' does not exist
#> 
#> embedded:functions/cd.fish (line 26): 
#>     builtin cd $argv
#>     ^
#> in function 'cd' with arguments '/no/such/dir'
#>  called on line 2
```

A command that fails before the last one doesn’t stop the render, just
as it doesn’t stop a script. `exit` ends the chunk, but not the session.
After an `exec`, or a crash, conch says that the session ended, and the
next chunk gets a fresh shell.

fish reads the whole of a chunk before it runs any of it, so a chunk
with a syntax error does nothing but say where the error is:

``` fish
echo "this doesn't run"
echo (count $fruits
#> fish (line 2): Unexpected end of string, expecting ')'
#> echo (count $fruits
#>      ^
```

## Colors

Colors that a program prints, as a terminal’s escape codes, show in web
pages, slides and PDFs. (Word, GitHub’s markdown and other formats get
the text without the codes.)

``` fish
echo (set_color --bold green)passed(set_color normal), (set_color red)failed(set_color normal)
```

    #> passed, failed

Most programs only print colors to a terminal, though, and a chunk isn’t
one. `colors: true` asks for them anyway:

``` fish
printf 'apple\nfig\nkiwi\n' | grep i
```

    #> fig
    #> kiwi

The [bash guide](https://www.kahle.io/conch/articles/bash.html#colors)
says how that works; it’s the same here.

Pandoc, which colors the code itself, doesn’t know fish. conch comes
with a grammar for it, which this page uses;
[`?fish_syntax`](https://www.kahle.io/conch/reference/fish_syntax.md)
shows how.

## Sessions

The `session` chunk option names the shell a chunk runs in; the default
is `"default"`. Each name is a fish of its own, so two can run side by
side:

``` fish
# a second fish, which has no $greeting
set -q greeting; or echo "no greeting here"
#> no greeting here
```

## From R

R code can read the shell’s variables and set them, so R and fish chunks
can work together, even in the text: the count, from inline R code, is
2.

``` r

fish_get("fruits")
#> [1] "apple" "fig"   "kiwi"

fish_set(n = 3, colors = c("red", "green"))
```

``` fish
for i in (seq $n); echo "$i: $colors"; end
#> 1: red green
#> 2: red green
#> 3: red green
```

Every variable in fish is a list of strings, so
[`fish_get()`](https://www.kahle.io/conch/reference/zsh_get.md) always
returns a character vector, and
[`fish_set()`](https://www.kahle.io/conch/reference/zsh_set.md) takes
one of any length. fish has no associative arrays, so names on the
vector are an error.

[`fish_run()`](https://www.kahle.io/conch/reference/zsh_run.md) runs
code in a session from R. It prints the output, or with `intern = TRUE`
returns the lines, as [`system()`](https://rdrr.io/r/base/system.html)
does:

``` r

fish_run("string upper $fruits", intern = TRUE)
#> [1] "APPLE" "FIG"   "KIWI"
```

[`fish_restart()`](https://www.kahle.io/conch/reference/zsh_restart.md)
kills a session; the next chunk or call that uses it starts a fresh one.

## Recordings

A `vhs` chunk with `shell: fish` records a terminal that starts as a
copy of the document’s fish, with its variables, functions and folder.
As in any terminal, fish colors the code as it’s typed, and suggests the
rest of it in gray. For other colors, set fish’s variables for them,
such as `fish_color_command`, in a `fish` chunk. The suggestions can be
names of files in the terminal’s folder, which show for a moment as you
type; `set -g fish_autosuggestion_enabled 0` turns them off. See
[`vignette("vhs", package = "conch")`](https://www.kahle.io/conch/articles/vhs.md).

## Chunk options

Along with knitr’s usual ones (`eval`, `echo`, `include`, `collapse`,
`results`, …), `fish` chunks take:

- `session`: the session to run in. Each name is its own shell; the
  default is `"default"`.
- `timeout`: seconds to wait before killing a hung session. The default
  is `getOption("conch.timeout", Inf)`.
- `error`: a non-zero exit status stops the render unless `error: true`.
- `engine.path`: the fish to start. `options(conch.fish = )` sets the
  default.
- `colors`: whether to ask programs for color, as above.
  `options(conch.colors = )` sets the default, which is `FALSE`.

## How it works

Each session is a fish process that conch holds open. For each chunk,
conch first asks a second fish where each command starts, without
running anything: a piece of the code is whole when fish can parse it by
itself. conch writes the code to a temporary file with a marker line
between commands, has the session `source` that file with stdin from
`/dev/null`, and splits the output at the markers. The markers pass
`$status` through untouched. fish reads all of its input before it runs
any of it, so a short loop in the session takes conch’s commands one at
a time.

## Things to know

- **No startup files.** fish starts with `--no-config`, so your
  `config.fish` doesn’t affect how a document renders, and neither do
  your universal variables: `set -U` works, but only for this session.
  If you want your setup, `source ~/.config/fish/config.fish` in a
  hidden chunk. Environment variables such as `PATH` come from R, and
  `fish_add_path` adds to it for the document.
- **`set -l` at the top of a chunk** makes a variable that lasts until
  the chunk ends. Plain `set` makes one that later chunks see.
- **Output goes through pipes, not a terminal.** That means programs
  print colors only when asked to (see [Colors](#colors)), `ls` prints
  one name per line, and a program’s stdout and stderr can interleave
  differently than they would in a terminal.
- **Background jobs** (`cmd &`) can print into a later chunk’s output.
- **Sessions last as long as the R process**, as R’s own variables do.
  `quarto render` and the RStudio buttons start a new R process each
  time, so every render starts fresh. If you render repeatedly from one
  R console, call `fish_restart(NULL)` between renders.
- **On another computer.**
  [`bash_connect()`](https://www.kahle.io/conch/reference/bash_connect.md)
  and
  [`zsh_connect()`](https://www.kahle.io/conch/reference/bash_connect.md)
  can put a session on another computer or in a container. There’s no
  such function for fish yet.
- **RStudio’s Run button** runs one chunk in the same session, and shows
  all of its output below it. It needs “Chunk Output Inline” on.
  Stopping a chunk ends its session.
- **In Positron, use
  [`run_chunk()`](https://www.kahle.io/conch/reference/run_chunk.md).**
  It runs the chunk at the cursor in its session, and
  [`?run_chunk`](https://www.kahle.io/conch/reference/run_chunk.md)
  shows how to put it on a key.
- **Caching saves no time.** A cached chunk shows its saved output, but
  conch runs its code again, discarding the output, so later chunks
  still see its effects. Quarto’s `freeze` works as usual.
- **Don’t cache the setup chunk.** If you turn caching on for every
  chunk, give the [`library(conch)`](https://www.kahle.io/conch/) chunk
  `cache: false`. knitr skips a cached R chunk that hasn’t changed, so
  otherwise conch may not load in a later render, and `fish` chunks
  don’t run.
