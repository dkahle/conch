# The knitr engines for zsh and bash chunks

Loading conch makes these knitr's `zsh` and `bash` engines, in place of
the built-in ones, which start a new shell for every chunk. Every `zsh`
chunk then runs in one long-lived zsh process, and every `bash` chunk in
one long-lived bash process (see
[`zsh_run()`](https://www.kahle.io/conch/reference/zsh_run.md)).

## Usage

``` r
eng_zsh(options)

eng_bash(options)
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

- `timeout`: seconds to wait before killing the session. Defaults to
  `getOption("conch.timeout", Inf)`.

- `error`: as with knitr's built-in shell engines, a non-zero exit
  status stops the render unless `error` is `TRUE`.

- `engine.path`: the shell to start, e.g. `/opt/homebrew/bin/bash`. It
  only matters for the chunk that starts a session. The options
  `conch.zsh` and `conch.bash` set the default.

On Windows, `bash` chunks run in the bash that comes with Git for
Windows, or else in one on the `PATH` (but not WSL's, which conch can't
use) or in Rtools's. Give `engine.path` or `conch.bash` the path of
another `bash.exe`, or of the folder it's installed in. `zsh` chunks run
in the zsh on the `PATH`, or else in MSYS2's (`pacman -S zsh` installs
it), and `conch.zsh` names another in the same way.

A cached chunk (`cache: true`) shows its saved output, but conch runs
its code again (discarding the output) so later chunks still see its
effects.
