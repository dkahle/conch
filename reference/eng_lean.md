# The knitr engine for Lean chunks

Loading conch makes this knitr's `lean` engine, and `lean4` another name
for it; both share the same sessions. Every `lean` chunk then runs in
one long-lived Lean process (see
[`lean_run()`](https://dkahle.github.io/conch/reference/lean_run.md)),
and each command's output appears right after its code: what `#eval`,
`#check` and the like show, and any warnings and errors. `trace_state`
in a proof shows the goals at that point.

## Usage

``` r
eng_lean(options)

eng_lean4(options)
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
these chunks understand `goals`: with `goals: true`, a proof splits
after each line where a tactic ends, and after each line that ends with
`by`, and the goals there show after it, as an editor's infoview shows
them with the cursor at the end of that line. A message then shows after
the line it's on. `options(conch.lean.goals = TRUE)` makes that the
default. Chunk options go on lines that start with `#|`, as in other
chunks.

Output follows the chunk's `comment` option in Lean's terms: with a
prefix set (knitr's `##`, or `#>`), output lines start with `--`
instead, so the code and its output read as valid Lean. With
`comment: ""` (Quarto's default), output appears as it is.

Every command runs, as in a .lean file, so an error doesn't stop the
chunk; but a chunk with an error stops the render unless `error` is
`TRUE`. Messages give positions as `<stdin>:<line>:<column>`, counting
lines from the top of the chunk.

Put the imports at the top of the first `lean` chunk of each session. In
a Lake project (see
[`lean_run()`](https://dkahle.github.io/conch/reference/lean_run.md)),
that can import the project's packages, such as Mathlib.
