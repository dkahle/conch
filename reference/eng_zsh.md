# The knitr engines for zsh, bash and fish chunks

Loading conch makes these knitr's `zsh` and `bash` engines, in place of
the built-in ones, which start a new shell for every chunk, and adds one
for `fish`, which knitr doesn't have. Every `zsh` chunk then runs in one
long-lived zsh process, every `bash` chunk in one long-lived bash
process, and every `fish` chunk in one long-lived fish process (see
[`zsh_run()`](https://www.kahle.io/conch/reference/zsh_run.md)).

## Usage

``` r
eng_zsh(options)

eng_bash(options)

eng_fish(options)
```

## Arguments

- options:

  Chunk options, from knitr.

## Value

The chunk's output, for knitr.

## Details

As in R chunks, each command's output appears right after its code. The
shell's own parser decides where commands start and end, so a command
that spans several lines (a loop, a heredoc, a line ending in `\`) stays
together. Use `results: hold` to put all the output after all the code.

Besides the usual chunk options (`eval`, `echo`, `include`, `results`,
...), these chunks understand:

- `session`: the session to run in, `"default"` unless you say
  otherwise. Each name is a separate shell process.
  [`bash_connect()`](https://www.kahle.io/conch/reference/bash_connect.md)
  and
  [`zsh_connect()`](https://www.kahle.io/conch/reference/bash_connect.md)
  put one on another computer or in a container; there's no such
  function for fish yet.

- `timeout`: seconds to wait before killing the session. Defaults to
  `getOption("conch.timeout", Inf)`.

- `error`: as with knitr's built-in shell engines, a non-zero exit
  status stops the render unless `error` is `TRUE`.

- `engine.path`: the shell to start, e.g. `/opt/homebrew/bin/bash`. It
  only matters for the chunk that starts a session. The options
  `conch.zsh`, `conch.bash` and `conch.fish` set the default.

- `colors`: whether to ask programs for color, `FALSE` unless
  `options(conch.colors = TRUE)` says otherwise.

Colors and styles that a program prints, as a terminal's escape codes,
show in HTML (revealjs slides too) and LaTeX documents. Colors of text
are adjusted so they can be read on light and dark pages. Every other
format, and a chunk with `results: asis`, gets the text without the
codes.

Most programs only print colors to a terminal, which a chunk isn't.
`colors: true` asks for them anyway while the chunk runs: it sets the
environment variables `FORCE_COLOR` and `CLICOLOR_FORCE`, which many
programs look for, unsets `NO_COLOR`, and gives `ls`, `grep`, `diff` and
`git` the option they need, except where another command reads what they
print, as in `ls | wc -l`. It does nothing in a format that can't show
colors.

On Windows, `bash` chunks run in the bash that comes with Git for
Windows, or else in one on the `PATH` (but not WSL's, which conch can't
use) or in Rtools's. Give `engine.path` or `conch.bash` the path of
another `bash.exe`, or of the folder it's installed in. `zsh` chunks run
in the zsh on the `PATH`, or else in MSYS2's (`pacman -S zsh` installs
it), and `conch.zsh` names another in the same way. conch can't run
`fish` chunks on Windows yet.

A cached chunk (`cache: true`) shows its saved output, but conch runs
its code again (discarding the output) so later chunks still see its
effects.

RStudio's button for running one chunk calls these engines too, and
shows the output below the chunk (with "Chunk Output Inline" on).
Stopping a chunk ends its session. In Positron, use
[`run_chunk()`](https://www.kahle.io/conch/reference/run_chunk.md).
