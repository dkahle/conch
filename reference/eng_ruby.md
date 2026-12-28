# The knitr engine for Ruby chunks

Loading conch makes this knitr's `ruby` engine. Every `ruby` chunk then
runs in one long-lived Ruby process (see
[`ruby_run()`](https://www.kahle.io/conch/reference/ruby_run.md)), and
each statement's output appears right after its code. (knitr's own
`ruby` engine starts a new Ruby for each chunk.)

## Usage

``` r
eng_ruby(options)
```

## Arguments

- options:

  Chunk options, from knitr.

## Value

The chunk's output, for knitr.

## Details

These chunks take the options shell chunks do: `session`, `timeout`,
`error` and `engine.path` (see
[`eng_zsh()`](https://www.kahle.io/conch/reference/eng_zsh.md)). They
have one of their own:

- `values`: whether the values of expressions show, as they do in irb,
  but without its `=> `. The default is `TRUE`. With `FALSE`, a chunk
  shows only what it prints, with `puts` and the like, as with knitr's
  own engine. For a whole document, use
  `knitr::opts_chunk$set(values = FALSE)`.

Some values never show, because they'd only be in the way: those of
assignments and definitions, `nil`, what loops such as `each` and
`times` return, and those of commands such as `require`, `include`, `p`
and `system`. To see one of them, put it in parentheses, as in
`(x = 5)`. When statements share a line, only the last one's value
shows.

An error stops the chunk, and the render unless `error` is `TRUE`. Then
the error shows after the statement that failed, and the code after it
shows without output. Messages have Ruby's own words. They call the code
`-e`, which is Ruby's name for code that isn't in a file, and count
lines from the top of the chunk; for an error in a method, that's the
chunk that defines it.

Code that reads input, with `gets` or `STDIN`, finds none. What a thread
prints after its chunk has ended shows in the next one. `at_exit` blocks
run if the code calls `exit`, but not when conch ends the session, as at
the end of a render.
