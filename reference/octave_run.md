# Run code in a persistent Octave session

Sends GNU Octave code to a long-lived Octave process, so the variables
and functions it defines are still there for the next call. This is what
`octave` chunks use. Each top-level statement runs in turn, in the base
workspace, as if it were typed at Octave's prompt, and its output prints
as Octave shows it there, without the blank lines at the start and end.
A trailing `;` hides a value. An error stops the code there, and
`return` ends it. A function can be defined anywhere in the code; code
before it can call it, as in MATLAB, and so can later calls.

## Usage

``` r
octave_run(
  code,
  session = "default",
  intern = FALSE,
  timeout = getOption("conch.timeout", Inf)
)
```

## Arguments

- code:

  Octave code, as a string or a character vector of lines.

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

The exit status: 0, 1 if the code stopped at an error, or 2 if it has a
syntax error, which Octave finds before running any of it. With
`intern = TRUE`, the output lines, with a `"status"` attribute when the
status isn't 0.

## Details

Octave is found from `options(conch.octave = )` (the `octave` program,
or the folder it's installed in), then `octave` or `octave-cli` on the
`PATH`, then the usual install locations. It starts without your
`.octaverc`, so a document renders the same on any machine.

Code can't ask for anything while it runs: `input()`, `keyboard`, and
`pause` with no argument are errors.

## Examples

``` r
if (FALSE) { # \dontrun{
octave_run("A = magic(4)")
octave_run("A(2, :)")
octave_run(c("sq(3)", "function y = sq(x)", "  y = x.^2;", "end"))
octave_restart()
} # }
```
