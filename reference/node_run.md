# Run code in a persistent Node session

Sends JavaScript code to a long-lived Node process, so the variables,
functions and classes it defines are still there for the next call,
along with the modules it loaded. This is what `node` chunks use. The
code runs much as in Node's REPL: the value of an expression prints as
Node's `util.inspect()` writes it, `await` works outside of functions,
and Node's own modules are there by name (`fs`, `path`, ...). Unlike in
the REPL, code can declare a `const`, a `let` or a `class` again that
earlier code declared, with the same word.

## Usage

``` r
node_run(
  code,
  session = "default",
  intern = FALSE,
  timeout = getOption("conch.timeout", Inf)
)
```

## Arguments

- code:

  JavaScript code, as a string or a character vector of lines.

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

[`require()`](https://rdrr.io/r/base/library.html) and `import` find
files and packages (in `node_modules`) from the folder that the session
started in, which is the document's.

An error stops the code there. A syntax error means that none of it
runs. `process.exit()` ends the session.

Before it returns, a call waits for what its code has started, such as
timers, requests and child processes, so what callbacks print isn't
lost. It doesn't wait for servers, nor for more than 5 seconds after the
code's last statement; what comes later shows with the next call. What
the code itself awaits can take as long as it likes.

Node is found from `options(conch.node = )` (the Node program, or the
directory it's installed in), then `node` on the `PATH`, then where
Homebrew, Node's own installers, Linux, nvm, fnm and Volta put it. It
has to be version 20.12 or newer.

## Examples

``` r
if (FALSE) { # \dontrun{
node_run("const shells = ['conch', 'whelk', 'cowrie']")
node_run("shells.map(s => s.length)")
node_restart()
} # }
```
