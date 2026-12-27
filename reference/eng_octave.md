# The knitr engine for Octave chunks

Loading conch makes this knitr's `octave` engine, in place of the
built-in one, which starts a new Octave for every chunk. Every `octave`
chunk then runs in one long-lived GNU Octave process (see
[`octave_run()`](https://www.kahle.io/conch/reference/octave_run.md)),
and each statement's output appears right after its code, as Octave
shows it at its prompt.

## Usage

``` r
eng_octave(options)
```

## Arguments

- options:

  Chunk options, from knitr.

## Value

The chunk's output, for knitr.

## Details

These chunks work as `matlab` chunks do (see
[`eng_matlab()`](https://www.kahle.io/conch/reference/eng_matlab.md)),
for people without MATLAB, and take the same options: `session`,
`timeout`, `error` and `engine.path` (see
[`eng_zsh()`](https://www.kahle.io/conch/reference/eng_zsh.md)), and
`fig.width`, `fig.height`, `dpi`, `dev` and the rest for figures. Every
figure open when the chunk ends becomes one of the document's, after the
last statement that ran while it was the current figure. Chunk options
go on lines that start with `#|`.

Octave draws without opening windows, but it needs one of two things: a
display (a screen that you're logged in at, or a virtual one, such as
`xvfb-run` makes on Linux), or gnuplot.

An error stops the chunk, and the render unless `error` is `TRUE`. Then
the error shows after the statement that failed, and the code after it
shows without output. Octave checks a chunk's syntax before running any
of it, so a syntax error means nothing runs. Line numbers in errors and
warnings count from the top of the chunk that the code is in.
