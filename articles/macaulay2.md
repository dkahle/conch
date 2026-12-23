# Macaulay2

knitr has no Macaulay2 engine of its own. With conch loaded, every
`macaulay2` chunk in a document runs in one long-lived M2 process: the
rings, ideals and functions one chunk makes are there for the chunks
after it. M2 reads each chunk as if you typed it at its prompt, so each
statement’s result follows its code, the way M2 shows it.

## Setting up

[Macaulay2](https://macaulay2.com/Downloads/) is free. On a Mac, install
it with Homebrew (`brew install macaulay2/tap/M2`); on Debian or Ubuntu,
`sudo apt install macaulay2`. There’s no Windows version: see [On
Windows](#on-windows). Then load conch in an R chunk at the top of the
document, which `include: false` can hide:

``` r

library(conch)
```

From there on, every `macaulay2` chunk runs in one shared M2. This
vignette is built that way.

## One M2 for the whole document

``` macaulay2
R = QQ[x, y, z];

I = ideal(x*y, y*z, x*z)
-- o2 = ideal (x*y, y*z, x*z)
-- 
-- o2 : Ideal of R

primaryDecomposition I
-- o3 = {ideal (y, x), ideal (z, x), ideal (z, y)}
-- 
-- o3 : List
```

As at M2’s prompt, each result is numbered, with its type on a line of
its own, and a trailing `;` hides the value. The numbers go on from
chunk to chunk, so a later chunk can use `oo` or `o2`:

``` macaulay2
codim o2
-- o4 = 2

betti res I
--             0 1 2
-- o5 = total: 1 3 2
--          0: 1 . .
--          1: . 3 2
-- 
-- o5 : BettiTally
```

A statement can span lines; M2 decides where each one ends:

``` macaulay2
mono = (n, k) ->
    ideal flatten entries basis(k, QQ[vars(0..n-1)])
-- o6 = mono
-- 
-- o6 : FunctionClosure

numgens mono(3, 2)
-- o7 = 6
```

## How results print

The `form` chunk option picks how results print: `standard` (the
default, as at M2’s prompt), `net` (the value alone, in 2D), `string`
(the value on one line, from `toString`) or `tex` (typeset as display
math, from `texMath`).

``` macaulay2
(x + y)^3
--  3     2        2    3
-- x  + 3x y + 3x*y  + y
```

``` macaulay2
(x + y)^3
-- x^3+3*x^2*y+3*x*y^2+y^3
```

``` macaulay2
gens gb I
```

\\ \left(\\\begin{array}{ccc} y\\z&x\\z&x\\y \end{array}\\\right) \\

`options(conch.macaulay2.form = "string")`, say, in the setup chunk
changes the default for every chunk.

Where an R chunk would mark output with `#>`, a `macaulay2` chunk starts
it with `--`, M2’s comment, as above, so the code and its output stay
valid Macaulay2. With `comment: ""` (Quarto’s default), output appears
as it is.

## Errors

An error stops the chunk, and the render unless the chunk has
`error: true`. Then the error follows the statement that failed, and the
code after it shows without output, since M2 stops reading at an error.
Messages give positions as `stdio:<line>:<column>`, counting lines from
the top of the chunk.

``` macaulay2
f = n -> 1/n;

f 0
-- stdio:1:10:(3):[6]: error: division by zero
-- stdio:3:1:(3):[5]: --back trace--

f 2
```

## `m2` chunks

`m2` chunks are the same as `macaulay2` ones, and they share their
session:

``` m2
numgens I
-- o13 = 3
```

## From R

[`macaulay2_run()`](https://www.kahle.io/conch/reference/macaulay2_run.md)
runs code in a session from R. It prints the output, or with
`intern = TRUE` returns the lines. It takes `form` too.

``` r

macaulay2_run("ideal(x^2, x*y)")
#>               2
#> o14 = ideal (x , x*y)
#> 
#> o14 : Ideal of R

macaulay2_run("(x + y)^2", form = "string", intern = TRUE)
#> [1] "x^2+2*x*y+y^2"
```

[`macaulay2_restart()`](https://www.kahle.io/conch/reference/zsh_restart.md)
kills a session; the next chunk or call that uses it starts a fresh M2.

## Finding M2

conch starts the M2 that `options(conch.macaulay2 = )` names (the
program, or the folder it’s installed in). Otherwise it looks for `M2`
on the `PATH`, then where Homebrew puts it, then in `/usr/bin`, then in
Macaulay2’s own Mac installs (`/Applications/Macaulay2-1.21`, say),
newest first. A chunk’s `engine.path` does the same for the chunk that
starts a session.

## On Windows

Macaulay2 runs on Windows in WSL, the Windows Subsystem for Linux.
[Install WSL](https://learn.microsoft.com/windows/wsl/install) with a
Linux such as Ubuntu, and Macaulay2 [in
that](https://github.com/Macaulay2/M2/wiki). conch, R and Quarto stay on
Windows: conch finds the `M2` in your default Linux and runs it there.
For another one, name it as Windows does:

``` r

options(conch.macaulay2 = "//wsl.localhost/Ubuntu/usr/bin/M2")
```

The code runs in the document’s folder, so relative paths work as usual,
but Linux has its own names for full ones: `C:/Users/you` is
`/mnt/c/Users/you`.

## Chunk options

Along with knitr’s usual ones (`eval`, `echo`, `include`, `collapse`,
`results`, …), `macaulay2` chunks take:

- `form`: how results print, `"standard"`, `"net"`, `"string"` or
  `"tex"`, as above.
- `session`: the session to run in. Each name is its own M2; the default
  is `"default"`.
- `timeout`: seconds to wait before killing a hung M2. The default is
  `getOption("conch.timeout", Inf)`.
- `error`: whether an error lets the render go on.
- `engine.path`: the M2 to start, as above.

## Colored code

Pandoc, which colors the code in R Markdown and Quarto documents, has no
grammar for Macaulay2, so `macaulay2` chunks show without colors unless
you give it one. conch comes with one, made from M2’s own lists of its
keywords, types, functions and constants, and
[`macaulay2_syntax()`](https://www.kahle.io/conch/reference/macaulay2_syntax.md)
gives its path. In R Markdown, pass it to pandoc in the output format’s
options, as this vignette does:

``` yaml
output:
  html_document:
    pandoc_args: !expr c("--syntax-definition", conch::macaulay2_syntax())
```

Quarto’s options can’t run R, so copy the file next to the document
once, with `file.copy(conch::macaulay2_syntax(), ".")`, and name it
there:

``` yaml
syntax-definitions:
  - macaulay2.xml
```

The output conch puts in a chunk starts with `--`, so it’s colored as a
comment.

## How it works

Each session is an M2 process that conch starts and holds open, with
conch’s own code loaded. For each chunk, conch writes the code to a
temporary file and has M2 read it with `input`, as if it were typed at
the prompt. conch’s own prompts mark where each statement starts, and
conch takes out M2’s echo of the code, leaving each statement’s output
after its code.

## Things to know

- **M2 starts with `-q`**, so your `init.m2` doesn’t run, and M2 doesn’t
  look for packages you installed in your home directory; load one with
  `needsPackage("Name", FileName => "<path to Name.m2>")`.
- **`exit` and `restart` end the session**; conch says so, and the next
  chunk gets a fresh M2.
- **Sessions last as long as the R process**, as R’s own variables do.
  `quarto render` and the RStudio buttons start a new R process each
  time, so every render starts fresh. If you render repeatedly from one
  R console, call `macaulay2_restart(NULL)` between renders.
- **Caching saves no time.** A cached chunk shows its saved output, but
  conch runs its code again, discarding the output, so later chunks
  still see its effects. Quarto’s `freeze` works as usual.
- **Don’t cache the setup chunk.** If you turn caching on for every
  chunk, give the [`library(conch)`](https://www.kahle.io/conch/) chunk
  `cache: false`. knitr skips a cached R chunk that hasn’t changed, so
  otherwise conch may not load in a later render, and `macaulay2` chunks
  don’t run.
