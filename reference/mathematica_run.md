# Run code in a persistent Mathematica session

Sends Wolfram Language code to a long-lived kernel, so the definitions
it makes are still there for the next call. This is what `mathematica`
chunks use. Each top-level expression is evaluated in turn, as in a
notebook, and each result that isn't `Null` is printed; a trailing `;`
hides it.

## Usage

``` r
mathematica_run(
  code,
  session = "default",
  intern = FALSE,
  timeout = getOption("conch.timeout", Inf),
  form = NULL
)
```

## Arguments

- code:

  Wolfram Language code, as a string or a character vector of lines.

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

  How results print: `"input"` (one line of InputForm), `"output"` (the
  2D OutputForm of the text kernel) or `"tex"` (TeXForm). The default
  comes from `getOption("conch.mathematica.form", "input")`.

## Value

The exit status: 0, 1 if the code has a syntax error, or 2 if its
evaluation was aborted. With `intern = TRUE`, the output lines, with a
`"status"` attribute when the status isn't 0.

## Details

The kernel is found from `options(conch.mathematica = )` (the kernel, or
the app or directory it's installed in), then the kernel WolframScript
is set up to use, then `WolframKernel`, `wolfram` or `math` on the
`PATH`, then the usual install locations, Wolfram Engine's included. It
needs a working license, which for a network license means the license
server must be reachable.

## Examples

``` r
if (FALSE) { # \dontrun{
mathematica_run("f[x_] := x^2")
mathematica_run("f[3]")
mathematica_run("Expand[(x + y)^3]", form = "output")
mathematica_restart()
} # }
```
