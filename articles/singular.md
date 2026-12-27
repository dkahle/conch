# Singular

knitr has no Singular engine of its own. With conch loaded, every
`singular` chunk in a document runs in one long-lived Singular process:
the rings, ideals and procedures one chunk makes are there for the
chunks after it, and so are the current ring and the libraries it
loaded. Singular reads each chunk as if you typed it at its prompt, and
each statement’s result follows its code, just as Singular prints it.

## Setting up

[Singular](https://www.singular.uni-kl.de) is free. On a Mac, install it
with Homebrew (`brew install singular`); on Debian or Ubuntu,
`sudo apt install singular`. conch hasn’t been tried with Singular on
Windows. Then load conch in an R chunk at the top of the document, which
`include: false` can hide:

``` r

library(conch)
```

From there on, every `singular` chunk runs in one shared Singular. This
vignette is built that way.

## One Singular for the whole document

``` singular
ring r = 0, (x, y, z), dp;
ideal i = xy - z2, x2 - yz, y2 - xz;

ideal g = groebner(i);
g;
// g[1]=y2-xz
// g[2]=xy-z2
// g[3]=x2-yz

dim(g);
// 1
mult(g);
// 3
```

The next chunk is still in the ring `r`, and has the ideal `i`:

``` singular
LIB "primdec.lib";
minAssGTZ(i);
// [1]:
//    _[1]=y-z
//    _[2]=x-z
// [2]:
//    _[1]=y2+yz+z2
//    _[2]=x+y+z
```

A statement can span lines, and as at Singular’s prompt, it ends with a
`;` or with a block’s closing brace:

``` singular
proc tjurina_total(poly f)
{
  ideal sing = f, jacob(f);
  return(vdim(groebner(sing)));
}

ring p = 0, (x, y), dp;
tjurina_total(y2 - x2*(x + 1));
// 1
```

## More examples

The equation of a surface, from a parametrization (Whitney’s umbrella):

``` singular
ring t = 0, (u, v, x, y, z), dp;
ideal graph = x - uv, y - u2, z - v;
eliminate(graph, uv);
// _[1]=yz2-x2
```

Where a circle meets a hyperbola, from a lexicographic Groebner basis,
and as numbers:

``` singular
ring s = 0, (x, y), lp;
ideal c = x2 + y2 - 5, xy - 2;
groebner(c);
// _[1]=y4-5y2+4
// _[2]=2x+y3-5y

LIB "solve.lib";
printlevel = -1; // so solve() doesn't explain what it returns
def S = solve(c, 6, "nodisplay");
setring S;
SOL;
// [1]:
//    [1]:
// -1
//    [2]:
// -2
// [2]:
//    [1]:
// -2
//    [2]:
// -1
// [3]:
//    [1]:
// 2
//    [2]:
// 1
// [4]:
//    [1]:
// 1
//    [2]:
// 2
```

A resolution’s Betti numbers:

``` singular
setring r;
resolution fr = mres(ideal(x2, xy, y2), 0);
print(betti(fr), "betti");
//            0     1     2
// ------------------------
//     0:     1     -     -
//     1:     -     3     2
// ------------------------
// total:     1     3     2
```

## How results print

Singular’s output is left as it is. Its own settings change it, such as
`short = 0`, which writes powers with `^`:

``` singular
short = 0;
g;
// g[1]=y^2-x*z
// g[2]=x*y-z^2
// g[3]=x^2-y*z
short = 1;
```

For typeset math, Singular’s `latex.lib` writes TeX, with the `$$`
around it. Let the chunk pass that on as it is, with `results: asis`:

```` markdown
```{singular}
#| results: asis
LIB "latex.lib";
texobj("", g);
```
````

\\ \left( \begin{array}{c} y^{2}-xz, \\ xy-z^{2}, \\ x^{2}-yz
\end{array} \right)\\

Where an R chunk would mark output with `#>`, a `singular` chunk starts
it with `//`, Singular’s comment, as above, so the code and its output
stay valid Singular. With `comment: ""` (Quarto’s default), output
appears as it is.

## Errors

An error stops the chunk, and the render unless the chunk has
`error: true`. Then the error follows the statement that failed, and the
code after it shows without output. Messages give positions as
`STDIN line <line>`, counting lines from the top of the chunk.

``` singular
ideal j = x2, xy;

std(jj);
//    ? `jj` is not defined
//    ? error occurred in or before STDIN line 3: `std(jj);`

std(j);
```

In an `if`, `for` or `while` block, or in `execute()`, an error ends
only that, as at Singular’s prompt, and Singular goes on with the next
statement. It still stops the render, unless the chunk has
`error: true`.

conch doesn’t run a statement that isn’t finished, such as one with a
missing `}`, and says so. Singular reads letters such as `é` and curly
quotes only in strings and comments. Anywhere else they’d make it quit,
so conch stops there too.

## From R

[`singular_run()`](https://www.kahle.io/conch/reference/singular_run.md)
runs code in a session from R. It prints the output, or with
`intern = TRUE` returns the lines.

``` r

singular_run("reduce(x3, g);")
#> z3

singular_run("vdim(std(ideal(x2, y3, z)));", intern = TRUE)
#> [1] "6"
```

[`singular_restart()`](https://www.kahle.io/conch/reference/zsh_restart.md)
kills a session; the next chunk or call that uses it starts a fresh
Singular.

## Finding Singular

conch starts the Singular that `options(conch.singular = )` names (the
program, or the folder it’s installed in). Otherwise it looks for
`Singular` on the `PATH`, then where Homebrew puts it, then in
`/usr/bin`. A chunk’s `engine.path` does the same for the chunk that
starts a session.

## Chunk options

Along with knitr’s usual ones (`eval`, `echo`, `include`, `collapse`,
`results`, …), `singular` chunks take:

- `session`: the session to run in. Each name is its own Singular; the
  default is `"default"`.
- `timeout`: seconds to wait before killing a computation that takes too
  long. The default is `getOption("conch.timeout", Inf)`.
- `error`: whether an error lets the render go on.
- `engine.path`: the Singular to start, as above.

## Colored code

Pandoc, which colors the code in R Markdown and Quarto documents, has no
grammar for Singular, so `singular` chunks show without colors unless
you give it one. conch comes with one, made from Singular’s own table of
its commands, and
[`singular_syntax()`](https://www.kahle.io/conch/reference/singular_syntax.md)
gives its path. In R Markdown, pass it to pandoc in the output format’s
options, as this vignette does:

``` yaml
output:
  html_document:
    pandoc_args: !expr c("--syntax-definition", conch::singular_syntax())
```

Quarto’s options can’t run R, so copy the file next to the document
once, with `file.copy(conch::singular_syntax(), ".")`, and name it
there:

``` yaml
syntax-definitions:
  - singular.xml
```

The output conch puts in a chunk starts with `//`, so it’s colored as a
comment.

## How it works

Each session is a Singular process that conch starts and holds open. For
each chunk, conch writes the code to a temporary file and has Singular
read it with `<`. Singular’s own `echo` setting makes it mark each line
as it reads it, so conch can tell which line printed what, and then
takes the marks out. Singular’s `monitor()` keeps a copy of what the
code prints, but not of error messages, which tells the two apart.

## Things to know

- **Singular starts with `--no-rc`**, so your `.singularrc` doesn’t run.
- **conch uses `echo` and `monitor()` itself**, so what a chunk does
  with them lasts only until its end.
- **A chunk can’t ask for input.** `read("")` gets an empty line, and
  `pause()` and the debugger (`~`) go on at once. A program that
  `system("sh", ...)` starts would wait forever, so give one that reads
  its input `</dev/null`. `help` prints Singular’s manual page rather
  than opening a browser.
- **Random numbers differ from render to render**, since Singular starts
  them from the clock. `system("random", 42);` in the first chunk makes
  them repeat.
- **`quit`, `exit` and `$` end the session**; conch says so, and the
  next chunk gets a fresh Singular.
- **Sessions last as long as the R process**, as R’s own variables do.
  `quarto render` and the RStudio buttons start a new R process each
  time, so every render starts fresh. If you render repeatedly from one
  R console, call `singular_restart(NULL)` between renders.
- **Caching saves no time.** A cached chunk shows its saved output, but
  conch runs its code again, discarding the output, so later chunks
  still see its effects. Quarto’s `freeze` works as usual.
- **Don’t cache the setup chunk.** If you turn caching on for every
  chunk, give the [`library(conch)`](https://www.kahle.io/conch/) chunk
  `cache: false`. knitr skips a cached R chunk that hasn’t changed, so
  otherwise conch may not load in a later render, and `singular` chunks
  don’t run.
