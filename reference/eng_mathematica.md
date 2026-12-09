# The knitr engine for Mathematica chunks

Loading conch makes this knitr's `mathematica` engine. Every
`mathematica` chunk then runs in one long-lived Wolfram kernel (see
[`mathematica_run()`](https://dkahle.github.io/conch/reference/mathematica_run.md)),
and each expression's output appears right after its code.

## Usage

``` r
eng_mathematica(options)

eng_wolfram(options)
```

## Arguments

- options:

  Chunk options, from knitr.

## Value

The chunk's output, for knitr.

## Details

`wolfram` chunks are the same engine, under the name that Positron and
VS Code give the language. They share the same sessions, so what a
`mathematica` chunk defines, a `wolfram` chunk can use.

Besides the options shell chunks take (`session`, `timeout`, `error`,
`engine.path`, see
[`eng_zsh()`](https://dkahle.github.io/conch/reference/eng_zsh.md)),
these chunks understand:

- `form`: how results print, `"input"` (the default, one line of
  InputForm), `"output"` (2D OutputForm) or `"tex"` (typeset as display
  math). `options(conch.mathematica.form = )` changes the default. A
  result in a form wrapper (`m // MatrixForm`, `Short[...]`,
  `x // InputForm`) or a layout (`Grid`, `Column`, `Row`) shows the way
  OutputForm shows it, whatever the chunk's form. In InputForm, objects
  that a notebook shows as a summary box (an `InterpolatingFunction`, a
  `SparseArray`, a fitted model) print as their one-line summary.

Graphics results (`Plot[...]` and friends) become figures, in the format
`dev` asks for (PNG, SVG, PDF or JPEG), so `fig.cap` and the other
figure options work as for R plots. They're `fig.width` wide, at `dpi`,
and as tall as the graphic's own `AspectRatio` makes them. (knitr needs
the png package to show a PNG at the right size when `fig.retina` isn't
1.) A list of graphics makes one figure each. Any other result that
holds graphics, such as a `Grid` of plots or a `Manipulate` (which shows
its first frame), makes one figure, scaled to `fig.width`. Exporting
them needs the Wolfram front end, which the kernel starts the first
time.

Output follows the chunk's `comment` option in Wolfram Language's terms:
with a prefix set (knitr's `##`, or `#>`), each expression's output
becomes a `(* ... *)` comment, so the code and its output read as valid
Wolfram Language. With `comment: ""` (Quarto's default), output appears
as it is.

A syntax error or an `Abort[]` stops the chunk, and the render unless
`error` is `TRUE`. Messages don't: they appear in the output, as
warnings do in R chunks.
