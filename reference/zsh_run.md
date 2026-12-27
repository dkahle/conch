# Run code in a persistent shell session

Sends `code` to a long-lived zsh, bash or fish process, so the
variables, functions, aliases, options and working directory it sets are
still there for the next call. This is what `zsh`, `bash` and `fish`
chunks use.

## Usage

``` r
zsh_run(
  code,
  session = "default",
  intern = FALSE,
  timeout = getOption("conch.timeout", Inf)
)

bash_run(
  code,
  session = "default",
  intern = FALSE,
  timeout = getOption("conch.timeout", Inf)
)

fish_run(
  code,
  session = "default",
  intern = FALSE,
  timeout = getOption("conch.timeout", Inf)
)
```

## Arguments

- code:

  Shell code, as a string or a character vector of lines.

- session:

  Session name. Each name is a separate shell process, and sessions of
  different shells are separate even when they share a name.

- intern:

  If `FALSE`, print the output and return the exit status invisibly. If
  `TRUE`, return the output lines, with a `"status"` attribute when the
  exit status isn't 0, as
  [`system()`](https://rdrr.io/r/base/system.html) does.

- timeout:

  Seconds to wait for the code to finish. If it takes longer, the
  session is killed and its state is lost.

## Value

The exit status, or the output lines when `intern = TRUE`.

## Details

The output is what the program printed, along with any escape codes for
colors, which a console that knows them shows as colors.

## Examples

``` r
zsh_run("greeting=hello")
zsh_run('print -r -- "$greeting from zsh $ZSH_VERSION"')
#> hello from zsh 5.9
zsh_run("print -l a b c", intern = TRUE)
#> [1] "a" "b" "c"
zsh_restart()
bash_run("greeting=hello")
bash_run('echo "$greeting from bash $BASH_VERSION"')
#> hello from bash 5.3.9(1)-release
bash_restart()
if (FALSE) { # .Platform$OS.type == "unix" && nzchar(Sys.which("fish"))
fish_run("set greeting hello")
fish_run('echo "$greeting from fish $version"')
fish_restart()
}
```
