# Run code in a persistent MATLAB session

Sends MATLAB code to a long-lived MATLAB process, so the variables and
functions it defines are still there for the next call. This is what
`matlab` chunks use. Each top-level statement runs in turn, in the base
workspace, as if it were typed at MATLAB's prompt, and its output prints
as MATLAB shows it there, without the blank lines at the start and end.
A trailing `;` hides a value. An error stops the code there. A function
(`function ... end`) can be defined anywhere in the code; code before it
can call it, and so can later calls.

## Usage

``` r
matlab_run(
  code,
  session = "default",
  intern = FALSE,
  timeout = getOption("conch.timeout", Inf)
)
```

## Arguments

- code:

  MATLAB code, as a string or a character vector of lines.

- session:

  Session name. Each name is a separate shell process, and sessions of
  different shells are separate even when they share a name.

- intern:

  If `FALSE`, print the output and return the exit status invisibly. If
  `TRUE`, return the output lines, with a `"status"` attribute when the
  exit status isn't 0, as
  [`system()`](https://rdrr.io/r/base/system.html) does.

- timeout:

  Seconds to wait for MATLAB to start, if the session needs starting,
  and then for the code to finish. If it takes longer, the session is
  killed and its state is lost.

## Value

The exit status: 0, 1 if the code stopped at an error, or 2 if it has a
syntax error, so none of it ran. With `intern = TRUE`, the output lines,
with a `"status"` attribute when the status isn't 0.

## Details

MATLAB is found from `options(conch.matlab = )` (the `matlab` program,
or the app or folder it's installed in), then `matlab` on the `PATH`,
then the usual install locations (`/Applications/MATLAB_R2024a.app`,
`/usr/local/MATLAB/R2024a`), newest release first. It starts with
`-nodisplay`, which takes about half a minute. MATLAB has no way to skip
your `startup.m`, so that runs. MATLAB has to start without asking for
anything: if it wants you to sign in to your MathWorks account, start it
once in a terminal and sign in there.

## Examples

``` r
if (FALSE) { # \dontrun{
matlab_run("A = magic(4);")
matlab_run("A(2, :)")
matlab_run(c("sq(3)", "function y = sq(x)", "  y = x.^2;", "end"))
matlab_restart()
} # }
```
