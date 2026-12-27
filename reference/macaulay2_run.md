# Run code in a persistent Macaulay2 session

Sends Macaulay2 code to a long-lived M2 process, so the rings, ideals
and functions it defines are still there for the next call. This is what
`macaulay2` chunks use. M2 reads the code as if it were typed at its
prompt: each statement's result prints as M2 shows it, `o5 = ...`, with
the result's type on an `o5 : ...` line, and the numbers go on from the
last call, so later code can use `o5` and `oo`. A trailing `;` hides the
value. An error stops the code there.

## Usage

``` r
macaulay2_run(
  code,
  session = "default",
  intern = FALSE,
  timeout = getOption("conch.timeout", Inf),
  form = NULL
)
```

## Arguments

- code:

  Macaulay2 code, as a string or a character vector of lines.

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

- form:

  How results print: `"standard"` (as at M2's prompt), `"net"` (the
  value alone, in 2D), `"string"` (the value on one line, from
  `toString`) or `"tex"` (TeX, from `texMath`). The default comes from
  `getOption("conch.macaulay2.form", "standard")`.

## Value

The exit status: 0, or 1 if the code stopped at an error. With
`intern = TRUE`, the output lines, with a `"status"` attribute when the
status isn't 0.

## Details

M2 is found from `options(conch.macaulay2 = )` (the M2 program, or the
directory it's installed in), then `M2` on the `PATH`, then the usual
install locations: Homebrew's, `/usr/bin`, and Macaulay2's own Mac
installs (`/Applications/Macaulay2-1.21`), newest first. It starts with
`-q`, so it skips your `init.m2` and the packages installed in your home
directory, and a document renders the same on any machine.

Macaulay2 has no Windows version, so on Windows, conch runs the `M2`
that's installed in WSL, the Windows Subsystem for Linux, in your
default distribution. To use another, name it as Windows does, as in
`options(conch.macaulay2 = "//wsl.localhost/Ubuntu/usr/bin/M2")`. The
code still runs in R's working directory, but Linux has its own names
for full paths: `C:/Users/you` is `/mnt/c/Users/you`.

## Examples

``` r
if (FALSE) { # \dontrun{
macaulay2_run("R = QQ[x, y]")
macaulay2_run("ideal(x^2, x*y)")
macaulay2_run("(x + y)^3", form = "string")
macaulay2_restart()
} # }
```
