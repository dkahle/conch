# The knitr engine for Singular chunks

Loading conch makes this knitr's `singular` engine. Every `singular`
chunk then runs in one long-lived Singular process (see
[`singular_run()`](https://www.kahle.io/conch/reference/singular_run.md)),
and each statement's output appears right after its code, as Singular
prints it.

## Usage

``` r
eng_singular(options)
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

Output follows the chunk's `comment` option in Singular's terms: with a
prefix set (knitr's `##`, or `#>`), output lines start with `//`
instead, so the code and its output read as valid Singular. With
`comment: ""` (Quarto's default), output appears as it is.

An error stops the chunk, and the render unless `error` is `TRUE`. Then
the error shows after the statement that failed, and the code after it
shows without output. (An error in an `if`, `for` or `while` block or in
`execute()` stops the render too, but with `error: true` the statements
after it run, as they do at Singular's prompt.) Messages give positions
as `STDIN line <line>`, counting lines from the top of the chunk. In a
procedure, Singular counts them its own way, from the procedure's start.

conch uses Singular's `echo` and `monitor()` itself, so what a chunk
does with them lasts only until its end.
