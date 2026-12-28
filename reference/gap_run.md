# Run code in a persistent GAP session

Sends GAP code to a long-lived GAP process, so the groups, functions and
variables it defines are still there for the next call, along with the
packages it loaded. This is what `gap` chunks use. GAP reads the code as
if it were typed at its prompt: each statement's value prints, unless
the statement ends with `;;`.

## Usage

``` r
gap_run(
  code,
  session = "default",
  intern = FALSE,
  timeout = getOption("conch.timeout", Inf)
)
```

## Arguments

- code:

  GAP code, as a string or a character vector of lines.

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

The exit status: 0, 1 if there was an error, or 2 if there was a syntax
error, so nothing ran. With `intern = TRUE`, the output lines, with a
`"status"` attribute when the status isn't 0.

## Details

An error stops the code there. GAP checks the code's syntax first, so
with a syntax error none of it runs.

GAP breaks its lines at R's `width` option, unless the code sets a width
of its own with `SizeScreen()`.

conch needs GAP 4.12 or later. GAP is found from `options(conch.gap = )`
(the GAP program, or the directory it's installed in), then `gap` on the
`PATH`, then where Homebrew, Linux and conda put it, then in a directory
such as `gap-4.16.1` in your home directory, `/opt` or `/usr/local`. It
starts with `-r`, so it skips your `gaprc` and `gap.ini`, and a document
renders the same on any machine. The packages in your own GAP directory
are still there. conch can't run GAP on Windows yet.

## Examples

``` r
if (FALSE) { # \dontrun{
gap_run("g := SymmetricGroup(4);;")
gap_run("Size(g); StructureDescription(DerivedSubgroup(g));")
gap_restart()
} # }
```
