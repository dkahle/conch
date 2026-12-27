# Run code in a persistent Singular session

Sends Singular code to a long-lived Singular process, so the rings,
ideals and procedures it defines are still there for the next call,
along with the current ring and the libraries it loaded. This is what
`singular` chunks use. Singular reads the code as if it were typed at
its prompt, and its results print just as Singular prints them.

## Usage

``` r
singular_run(
  code,
  session = "default",
  intern = FALSE,
  timeout = getOption("conch.timeout", Inf)
)
```

## Arguments

- code:

  Singular code, as a string or a character vector of lines.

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

The exit status: 0, or 1 if there was an error. With `intern = TRUE`,
the output lines, with a `"status"` attribute when the status isn't 0.

## Details

An error stops the code there, except in a place where Singular itself
goes on: an error in an `if`, `for` or `while` block, in `execute()` or
in a file that the code reads with `<` ends only that. The status is 1
all the same.

Singular is found from `options(conch.singular = )` (the Singular
program, or the directory it's installed in), then `Singular` on the
`PATH`, then where Homebrew and Linux put it. It starts with `--no-rc`,
so it skips your `.singularrc`, and a document renders the same on any
machine.

## Examples

``` r
if (FALSE) { # \dontrun{
singular_run("ring r = 0, (x, y), dp;")
singular_run("ideal i = x2 - y, xy - 1; std(i);")
singular_restart()
} # }
```
