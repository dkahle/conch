# The knitr engine for MATLAB chunks

Loading conch makes this knitr's `matlab` engine. Every `matlab` chunk
then runs in one long-lived MATLAB process (see
[`matlab_run()`](https://dkahle.github.io/conch/reference/matlab_run.md)),
and each statement's output appears right after its code, as MATLAB
shows it at its prompt, without the blank lines MATLAB puts before and
after each value.

## Usage

``` r
eng_matlab(options)
```

## Arguments

- options:

  Chunk options, from knitr.

## Value

The chunk's output, for knitr.

## Details

Besides the options shell chunks take (`session`, `timeout`, `error`,
`engine.path`, see
[`eng_zsh()`](https://dkahle.github.io/conch/reference/eng_zsh.md)),
these chunks make figures. Every figure open when the chunk ends becomes
one, `fig.width` by `fig.height` inches at `dpi`, in the format `dev`
asks for (PNG, SVG, PDF or JPEG), so `fig.cap` and the other figure
options work as for R plots. A figure shows after the last statement
that ran while it was the current figure: a plot shows with the `title`
and labels the statements after it add, and a new `figure` takes over
from there. Figures close when the chunk ends.

Output follows the chunk's `comment` option in MATLAB's terms: with a
prefix set (knitr's `##`, or `#>`), output lines start with `%` instead,
so the code and its output read as valid MATLAB. With `comment: ""`
(Quarto's default), output appears as it is. Chunk options likewise go
on lines that start with `%|`, as in `%| fig-width: 6`; Quarto rejects
`#|` in a `matlab` chunk.

An error stops the chunk, and the render unless `error` is `TRUE`. Then
the error shows after the statement that failed, and the code after it
shows without output. MATLAB checks a chunk's syntax before running any
of it, so a syntax error means nothing runs. Warnings don't stop
anything. Line numbers in the errors and warnings of a function that a
chunk defines count from the top of that chunk.

MATLAB takes about half a minute to start, which the first chunk of each
session waits for; its `timeout` covers that wait, and then the chunk.
