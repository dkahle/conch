# The knitr engine for Sage chunks

Loading conch makes this knitr's `sage` engine. Every `sage` chunk then
runs in one long-lived Sage process (see
[`sage_run()`](https://www.kahle.io/conch/reference/sage_run.md)), and
each statement's output appears right after its code.

## Usage

``` r
eng_sage(options)
```

## Arguments

- options:

  Chunk options, from knitr.

## Value

The chunk's output, for knitr.

## Details

The code means what it does at Sage's prompt: `2^10` is a power, `1/2`
is exact, `R.<x> = QQ[]` and `f(x) = x^2` work, everything in Sage is
there without an import, and `x` is a variable. The value of a statement
that is only an expression shows as at the prompt, and its lines are as
long as R's `width` option allows. A `;` at the end of the line hides
it. What only the prompt has isn't there: IPython's magics (`%time`,
`!ls`, `f?`), and what your `init.sage` defines, since conch doesn't
read it. (`time` before a statement works.) The code is colored as
Python, unless the chunk option `lang` says otherwise.

Besides the options shell chunks take (`session`, `timeout`, `error`,
`engine.path`, see
[`eng_zsh()`](https://www.kahle.io/conch/reference/eng_zsh.md)), these
chunks understand `form`: how values print, `"standard"` (the default,
as at the prompt), `"ascii_art"` or `"unicode_art"` (drawn with
characters, in 2D), or `"tex"` (typeset as display math).
`options(conch.sage.form = )` changes the default. With `"standard"`,
`show(v)` typesets one value, as in a notebook.

Plots become the document's figures: a plot that is a statement's value,
`show(P)`, `P.show()`, and matplotlib's figures, at `plt.show()` or, if
they're still open, at the end of the chunk. They follow the chunk
options `fig.width`, `fig.height`, `dpi`, `dev` (PNG, SVG, PDF or JPEG),
`fig.cap` and so on, unless the code sets its own `figsize` or `dpi`. A
plot's empty margins are trimmed, so it comes out a little smaller than
that. 3D plots show as still pictures, as PNG (or JPEG). Animations show
as GIFs, if Sage finds ImageMagick or FFmpeg, which it needs to make
them.

An error stops the chunk (and the render, unless `error` is `TRUE`), and
shows as Python's do, with lines counted from the start of the chunk,
and without the steps inside Sage. If there's a syntax error, none of
the chunk runs.
