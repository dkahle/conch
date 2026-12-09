# The knitr engine for Macaulay2 chunks

Loading conch makes this knitr's `macaulay2` engine, and `m2` another
name for it; both share the same sessions. Every `macaulay2` or `m2`
chunk then runs in one long-lived M2 process (see
[`macaulay2_run()`](https://dkahle.github.io/conch/reference/macaulay2_run.md)),
and each statement's output appears right after its code.

## Usage

``` r
eng_macaulay2(options)

eng_m2(options)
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
these chunks understand `form`: how results print, `"standard"` (the
default, as at M2's prompt), `"net"` (the value alone, in 2D),
`"string"` (on one line) or `"tex"` (typeset as display math).
`options(conch.macaulay2.form = )` changes the default.

Output follows the chunk's `comment` option in Macaulay2's terms: with a
prefix set (knitr's `##`, or `#>`), output lines start with `--`
instead, so the code and its output read as valid Macaulay2. With
`comment: ""` (Quarto's default), output appears as it is.

An error stops the chunk, and the render unless `error` is `TRUE`. Then
the error shows after the statement that failed, and the code after it
shows without output, since M2 stops reading at an error. Messages give
positions as `stdio:<line>:<column>`, counting lines from the top of the
chunk the code is in.
