# Run code in a persistent Ruby session

Sends Ruby code to a long-lived Ruby process, so the variables, methods
and classes it defines are still there for the next call, along with the
libraries it loaded. This is what `ruby` chunks use. The code runs at
Ruby's top level, as a script's does, and the value of an expression
prints as `inspect` writes it, as in irb.

## Usage

``` r
ruby_run(
  code,
  session = "default",
  intern = FALSE,
  timeout = getOption("conch.timeout", Inf)
)
```

## Arguments

- code:

  Ruby code, as a string or a character vector of lines.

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

The exit status: 0, or 1 if there was an error (2 if it was a syntax
error). With `intern = TRUE`, the output lines, with a `"status"`
attribute when the status isn't 0.

## Details

An error stops the code there. A syntax error means that none of it
runs. A `return` outside of a method ends the code quietly, as it ends a
script, and `exit` ends the session.

Ruby is found from `options(conch.ruby = )` (the Ruby program, or the
directory it's installed in), then `ruby` on the `PATH`, then where
rbenv, asdf, mise, RVM, Homebrew and the installer for Windows put it.
The Ruby that comes with macOS is from 2018, so conch takes that one
only if it finds no other. Ruby has to be version 2.6 or newer. It
doesn't read your `.irbrc`, so a document renders the same on any
machine.

## Examples

``` r
if (FALSE) { # \dontrun{
ruby_run("words = %w[conch whelk cowrie]")
ruby_run("words.map(&:length)")
ruby_restart()
} # }
```
