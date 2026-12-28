# The knitr engine for Node chunks

Loading conch makes this knitr's `node` engine. Every `node` chunk then
runs in one long-lived Node process (see
[`node_run()`](https://www.kahle.io/conch/reference/node_run.md)), and
each statement's output appears right after its code. (knitr's own
`node` engine starts a new Node for each chunk.)

## Usage

``` r
eng_node(options)
```

## Arguments

- options:

  Chunk options, from knitr.

## Value

The chunk's output, for knitr.

## Details

These chunks take the options shell chunks do: `session`, `timeout`,
`error` and `engine.path` (see
[`eng_zsh()`](https://www.kahle.io/conch/reference/eng_zsh.md)). In
Quarto, their options go in lines that start with `//|`. They have one
of their own:

- `values`: whether the values of expressions show, as they do in Node's
  REPL. The default is `TRUE`. With `FALSE`, a chunk shows only what it
  prints, with `console.log()` and the like, as with knitr's own engine.
  For a whole document, use `knitr::opts_chunk$set(values = FALSE)`.

Some values never show, because they'd only be in the way: `undefined`,
those of assignments, the `true` of `process.stdout.write()`, the
promise that `.then()` returns, and what `setTimeout()`,
`server.listen()`, `stream.on()` and the like do, which are timers and
event emitters. To see an assignment's value, put it in parentheses, as
in `(x = 5)`. To see one of the others, use `console.log()`.

Output follows the chunk's `comment` option in JavaScript's terms: with
a prefix set (knitr's `##`, or `#>`), output lines start with `//`
instead, so the code and its output read as valid JavaScript. With
`comment: ""` (Quarto's default), output appears as it is.

An error stops the chunk, and the render unless `error` is `TRUE`. Then
the error shows after the statement that failed, and the code after it
shows without output. The same goes for an error in a callback, and for
a promise that fails and that nobody handles. Messages are Node's own.
They call the code `[eval]`, which is Node's name for code that isn't in
a file, and count lines from the top of the chunk; for an error in a
function, that's the chunk that defines it.

What callbacks print shows at the end of the chunk that started them, if
it comes within 5 seconds (see
[`node_run()`](https://www.kahle.io/conch/reference/node_run.md)). To
have it earlier, or to wait for longer, `await` it.

A chunk can use `import x from "y"`, which runs as `await import("y")`
does. `export` and TypeScript are syntax errors. Code that reads
standard input finds none.
