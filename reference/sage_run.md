# Run code in a persistent Sage session

Sends Sage code to a long-lived Sage process, so variables, rings and
functions it defines are still there for the next call. This is what
`sage` chunks use. (See
[`eng_sage()`](https://www.kahle.io/conch/reference/eng_sage.md) for how
a session differs from Sage's prompt.)

## Usage

``` r
sage_run(
  code,
  session = "default",
  intern = FALSE,
  timeout = getOption("conch.timeout", Inf),
  form = NULL
)
```

## Arguments

- code:

  Sage code, as a string or a character vector of lines.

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

  How values print; see
  [`eng_sage()`](https://www.kahle.io/conch/reference/eng_sage.md).
  `NULL` means `getOption("conch.sage.form", "standard")`.

## Value

The exit status: 0, or 1 if there was an error. With `intern = TRUE`,
the output lines, with a `"status"` attribute when the status isn't 0.

## Details

Sage is found from `options(conch.sage = )` (the Sage program, or the
app or directory it's installed in), then `sage` on the `PATH`, then the
places where its installers put it:

- macOS: the app (`brew install --cask sage`, or the installer from
  <https://github.com/3-manifolds/Sage_macOS/releases>).

- Linux and macOS: conda-forge's `sage`, in an environment whose name
  starts with "sage" (`conda create -n sage -c conda-forge sage`).
  Debian has a `sagemath` package too, but some versions of Ubuntu,
  26.04 among them, don't.

- Windows: Sage only runs in WSL there, so R has to run in WSL as well.

Sage takes a few seconds to start (once per session), and its first
start on a computer can take more than a minute. For the call that
starts a session, `timeout` covers the start, and then the code.

## Examples

``` r
if (FALSE) { # \dontrun{
sage_run("factor(2^64 - 1)")
sage_run("R.<x, y> = QQ[]")
sage_run("R.ideal(x^2 + y^2 - 1, x - y).groebner_basis()")
sage_run("latex(integrate(sqrt(x), x))", intern = TRUE)
sage_restart()
} # }
```
