# The knitr engine for GAP chunks

Loading conch makes this knitr's `gap` engine. Every `gap` chunk then
runs in one long-lived GAP process (see
[`gap_run()`](https://www.kahle.io/conch/reference/gap_run.md)), and
each statement's value appears right after its code, as at GAP's prompt.
A statement that ends with `;;` shows no value.

## Usage

``` r
eng_gap(options)
```

## Arguments

- options:

  Chunk options, from knitr.

## Value

The chunk's output, for knitr.

## Details

These chunks take the options shell chunks do: `session`, `timeout`,
`error` and `engine.path` (see
[`eng_zsh()`](https://www.kahle.io/conch/reference/eng_zsh.md)).

An error stops the chunk, and the render unless `error` is `TRUE`. Then
the error shows after the statement that failed, and the code after it
shows without output. With a syntax error, none of the chunk runs.
Messages give positions as `*stdin*:<line>`, counting lines from the top
of the chunk.

`quit;` and `QUIT;` end the session. The next chunk starts a fresh one.
