# Sage

knitr has no Sage engine of its own. With conch loaded, every `sage`
chunk in a document runs in one long-lived Sage process: the rings,
functions and variables one chunk makes are there for the chunks after
it, each value follows the statement that made it, as Sage shows it at
its prompt, and plots become the document’s figures.

## Setting up

[Sage](https://www.sagemath.org) is free.

- On a Mac, install the app: `brew install --cask sage`, or the
  installer from [its download
  page](https://github.com/3-manifolds/Sage_macOS/releases).
- On Linux, get it from conda-forge, with
  `conda create -n sage -c conda-forge sage`. Debian has it as
  `sudo apt install sagemath`, but some versions of Ubuntu, 26.04 among
  them, don’t.
- On Windows, Sage only runs in WSL, so R has to run there too.

Then load conch in an R chunk at the top of the document, which
`include: false` can hide:

``` r

library(conch)
```

From there on, every `sage` chunk runs in one shared Sage. Sage takes a
few seconds to start, so the first `sage` chunk of a render waits for
it; the rest don’t. Its very first start on a computer can take more
than a minute. This vignette is built that way.

## One Sage for the whole document

``` python
R.<a, b> = QQ[]
I = R.ideal(a^2 + b^2 - 5, a*b - 2)

I.groebner_basis()
#> [b^3 + 2*a - 5*b, a^2 + b^2 - 5, a*b - 2]
```

The next chunk finds `R` and `I` where the first left them:

``` python
I.vector_space_dimension()
#> 4

(a^2 - b^2).reduce(I)
#> -2*b^2 + 5
```

The code means what it does at Sage’s prompt. `2^10` is a power, `1/3`
is exact, `f(t) = ...` makes a function, everything in Sage is there
without an import, and `x` is a variable:

``` python
2^100 - 1/3
#> 3802951800684688204490109616127/3

f(t) = t^3 - 2*t

f.diff(t)
#> t |--> 3*t^2 - 2

solve(x^2 - 3*x + 1 == 0, x)
#> [x == -1/2*sqrt(5) + 3/2, x == 1/2*sqrt(5) + 3/2]
```

A statement can span lines, and as at the prompt, only the value of an
expression on its own prints. A `;` at the end of the line hides it:

``` python
def sum_of_squares(n):
    """The ways to write n as a sum of two squares."""
    return [(i, j) for i in range(isqrt(n) + 1)
            for j in range(i, isqrt(n) + 1) if i^2 + j^2 == n]

sum_of_squares(325)
#> [(1, 18), (6, 17), (10, 15)]

var("u v");
```

## How values print

They print as at Sage’s prompt, in lines as wide as R’s `width` option
allows. The `form` chunk option picks another way: `ascii_art` or
`unicode_art`, which draw a value with characters, or `tex`, which
typesets it as display math.

``` python
integral(x^2 / (x^3 + 1), x)
#>    ⎛ 3    ⎞
#> log⎝x  + 1⎠
#> ───────────
#>      3

matrix(QQ, 2, [1, 1/2, 1/3, 1/4])
#> ⎛  1 1/2⎞
#> ⎝1/3 1/4⎠
```

``` python
integral(x^2 / (x^3 + 1), x)
```

\\ \frac{1}{3} \\ \log\left(x^{3} + 1\right) \\

``` python

matrix(QQ, 2, [1, 1/2, 1/3, 1/4])
```

\\ \left(\begin{array}{rr} 1 & \frac{1}{2} \\ \frac{1}{3} & \frac{1}{4}
\end{array}\right) \\

What Sage has no TeX for, such as a string, prints as usual.
`options(conch.sage.form = "tex")`, say, in the setup chunk changes the
default for every chunk.

To typeset a single value, use `show()`, which can put text before it
too:

``` python
f.integrate(t)
#> t |--> 1/4*t^4 - t^2

show("An antiderivative:", f.integrate(t))
```

\\ \text{An antiderivative:}\\ t \\ {\mapsto}\\ \frac{1}{4} \\ t^{4} -
t^{2} \\

## Figures

A plot that is a statement’s value becomes one of the document’s
figures, right after its code, and so does one that `show()` shows.
Captions, cross-references and the other figure options work as they do
for R plots.

``` python
wave = plot(sin(x), (x, 0, 2*pi), legend_label="$\\sin x$")

wave + plot(x - x^3/6, (x, 0, 3), color="gray", linestyle="--",
            legend_label="its Taylor polynomial")
```

![](sage-unnamed-chunk-9-1.png)

A graph is text at Sage’s prompt, so it takes `show()` to draw it:

``` python
G = graphs.PetersenGraph()
G
#> Petersen graph: Graph on 10 vertices

show(G)
```

![](sage-unnamed-chunk-10-1.png)

A plot is about `fig.width` by `fig.height` inches (its empty margins
are trimmed), at `dpi`, in the format `dev` asks for (`fig-format` in
Quarto): PNG, SVG, PDF or JPEG. If the code gives `figsize` or `dpi`
itself, that counts instead.

3D plots show as still pictures, which Sage’s ray tracer draws, always
as PNG (or JPEG). Sage stretches them to fill the box around them, so a
sphere looks like an egg; `show(sphere(), aspect_ratio=1)` keeps the
shape. For another point of view, turn the plot first, with its
`rotate()`.

``` python
plot3d(u^2 - v^2, (u, -1, 1), (v, -1, 1)).rotate((0, 0, 1), pi/6)
```

![](sage-unnamed-chunk-11-1.png)

matplotlib works too. `plt.show()` puts its figures in the document, and
those still open when the chunk ends come after its last statement:

``` python
import matplotlib.pyplot as plt

fig, ax = plt.subplots()
ax.bar(range(1, 13), [euler_phi(n) for n in range(1, 13)]);
ax.set_xlabel("n");
```

![](sage-unnamed-chunk-12-1.png)

## Errors

An error stops the chunk, and the render unless the chunk has
`error: true`. Then the error follows the statement that failed, and the
code after it shows without output. It looks as in Python, without the
steps inside Sage, and gives positions as `File "<stdin>", line <line>`,
counting lines from the top of the chunk.

``` python
def inverse(n):
    return 1/n

inverse(4)
#> 1/4

inverse(0)
#> Traceback (most recent call last):
#>   File "<stdin>", line 6, in <module>
#>     inverse(0)
#>   File "<stdin>", line 2, in inverse
#>     return 1/n
#> ZeroDivisionError: rational division by zero

inverse(2)
```

Python checks a chunk’s syntax before any of it runs, so a syntax error
anywhere means none of the chunk runs:

``` python
print("this would have printed")
y = (1
#>   File "<stdin>", line 2
#>     y = (1
#> SyntaxError: '(' was never closed
```

## From R

[`sage_run()`](https://www.kahle.io/conch/reference/sage_run.md) runs
code in a session from R. It prints the output, or with `intern = TRUE`
returns the lines. It takes `form` too.

``` r

sage_run("factor(2^64 - 1)")
#> 3 * 5 * 17 * 257 * 641 * 65537 * 6700417

sage_run("f.diff(t)", form = "tex", intern = TRUE)
#> [1] "t \\ {\\mapsto}\\ 3 \\, t^{2} - 2"
```

[`sage_restart()`](https://www.kahle.io/conch/reference/zsh_restart.md)
kills a session; the next chunk or call that uses it starts a fresh
Sage.

## Finding Sage

conch starts the Sage that `options(conch.sage = )` names: the `sage`
program, or the app or folder it’s installed in, such as
`/Applications/SageMath-10-9.app` or a conda environment. Otherwise it
looks for `sage` on the `PATH`, then in `/usr/local/bin`, then for the
newest app in `/Applications`, then for a conda environment whose name
starts with “sage” in the usual places (`~/miniforge3` and the like). A
chunk’s `engine.path` does the same for the chunk that starts a session.

## Chunk options

Along with knitr’s usual ones (`eval`, `echo`, `include`, `fig-width`,
…), `sage` chunks take:

- `form`: how values print, `"standard"`, `"ascii_art"`, `"unicode_art"`
  or `"tex"`, as above.
- `session`: the session to run in. Each name is its own Sage; the
  default is `"default"`.
- `timeout`: seconds to wait before killing a computation that takes too
  long. The default is `getOption("conch.timeout", Inf)`. For the chunk
  that starts a session, it covers the start, and then the code.
- `error`: whether an error lets the render go on.
- `engine.path`: the Sage to start, as above.

## How it works

Each session is a Python program that conch has Sage run, and that stays
in the background. For each chunk, conch writes the code to a temporary
file. Sage’s own preparser turns it into Python, Python’s parser splits
that into statements, and they run one at a time, as if they were typed
at the prompt. Sage’s display code decides how each value shows. A
marker follows each statement, and conch splits the output at the
markers.

Pandoc has no grammar for Sage’s code, so it’s colored as Python. To
change that, set the chunk option `lang`.

## Things to know

- **IPython’s magics don’t work**: `%time`, `!ls`, `f?` and so on belong
  to the prompt, not to Sage. A chunk that has one doesn’t run, and says
  so. `time` before a statement does work, and `help(f)` prints what
  `f?` would show.
- **Your `init.sage` doesn’t run**, so a document doesn’t depend on it.
- **The Mac app hides Python’s warnings**, at its own prompt too. To see
  them, start with `import warnings; warnings.simplefilter("default")`.
- **`import` and [`load()`](https://rdrr.io/r/base/load.html) look in
  the document’s folder** first, where the session starts.
- **A chunk can’t ask for input.** `input()` finds its end at once.
- **Random results differ from render to render.** `set_random_seed(42)`
  in the first chunk makes them repeat.
- **Animations become GIFs**, if Sage finds ImageMagick or FFmpeg, which
  it needs to make them.
- **`quit` and `exit` end the session**; conch says so, and the next
  chunk gets a fresh Sage.
- **Sessions last as long as the R process**, as R’s own variables do.
  `quarto render` and the RStudio buttons start a new R process each
  time, so every render starts fresh. If you render repeatedly from one
  R console, call `sage_restart(NULL)` between renders.
- **Caching saves no time.** A cached chunk shows its saved output, but
  conch runs its code again, discarding the output, so later chunks
  still see its effects. Quarto’s `freeze` works as usual.
- **Don’t cache the setup chunk.** If you turn caching on for every
  chunk, give the [`library(conch)`](https://www.kahle.io/conch/) chunk
  `cache: false`. knitr skips a cached R chunk that hasn’t changed, so
  otherwise conch may not load in a later render, and `sage` chunks
  don’t run.
