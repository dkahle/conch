# The knitr engine for vhs chunks: terminal recordings

A `vhs` chunk is a tape for [VHS](https://github.com/charmbracelet/vhs):
a script of what to type in a terminal, and when. conch has VHS record
it, and the recording becomes the chunk's figure: a video that plays
when its slide comes up, in a revealjs deck.

## Usage

``` r
eng_vhs(options)
```

## Arguments

- options:

  Chunk options, from knitr.

## Value

The chunk's output, for knitr.

## Details

    ```{vhs}
    Type "git log --oneline --graph"
    Enter
    Sleep 3s
    ```

The terminal starts as a copy of a `zsh`, `bash` or `fish` session: in
its folder, with its variables, functions and aliases. Nothing the tape
does changes the session itself. When there's no session yet, the
terminal starts with a new shell in the document's folder.

The chunk option `shell` (or a `Set Shell` in the tape) can also name a
language, for a recording of its console. It starts as a copy of what
the document has set up in that language, with a warning about what it
finds that it can't copy:

- `shell: R` copies the document's own R: its folder, its objects, its
  packages (but conch), its random seed, and the options that change how
  R prints numbers and fits models.

- `shell: python` copies the Python that the document's `python` chunks
  use, with reticulate: its variables, functions, classes, modules,
  folder, `sys.path` and random state. If there's none running, it's a
  new `python3`, or the one in the environment variable
  `RETICULATE_PYTHON`. This takes Python 3.8 or later.

- `shell: matlab` copies a `matlab` session: its variables, the
  functions and classes that chunks define, its folder, path, random
  state and `format`. MATLAB needs about half a minute to start for each
  recording, so use `cache: true`. Not on Windows.

- `shell: mathematica` (or `wolfram`) copies a `mathematica` session to
  a Wolfram kernel's text console: its folder, definitions, packages,
  changed options, settings and random state, with `%` as its last
  result. It takes a second kernel, and a license often allows only two
  at a time.

- `shell: macaulay2` (or `m2`) copies a `macaulay2` session, with its
  output numbers and random numbers. Macaulay2 can't save these, so the
  recording runs the session's code again before it starts, with all
  that the code does, such as writing files. To leave slow code out,
  give the recording a session of its own.

Plots don't show in any of these, since a terminal would open a window
for one. What only works in the process that made it, such as an open
file or a database connection, has to be made again in the tape.

conch picks the output file, so the tape needs no `Output` line; it
leaves out one for a GIF, MP4 or WebM. Any `Set` lines go at the top of
the tape, as always. To give every recording the same look, put `Set`
lines in the `conch.vhs.settings` option, for instance
`options(conch.vhs.settings = c('Set Theme "Dracula"', "Set FontSize 32"))`;
a tape's own come after them. In revealjs, recordings are 1600 by 800
pixels with a `FontSize` of 38, unless you say otherwise. Everywhere
else they start from VHS's own settings.

Besides the usual chunk options (`eval`, `echo`, `include`, `error`,
...), these chunks understand:

- `format`: `"mp4"`, `"webm"`, `"gif"`, or `"png"` for a still of the
  last screen. The default is `"mp4"` in HTML and revealjs, `"png"` in
  PDF, and `"gif"` in other formats, such as GitHub markdown and Word.

- `session`: the session to copy, `"default"` unless you say otherwise.
  (R and Python have only one.)

- `shell`: what to record, `"zsh"`, `"bash"`, `"fish"` or one of the
  languages above, when the tape has no `Set Shell`. The default is the
  shell that has a session by that name, or `"bash"` if none has, or
  more than one.

- `colors`: whether programs show colors, `TRUE` unless
  `options(conch.colors = FALSE)` says otherwise. In a `zsh` or `bash`
  recording, `ls`, `grep` and `diff` then use them too, unless the
  session has its own alias or function by that name. A `fish` recording
  gets fish's default colors for what's typed, unless the session has
  set its own.

- `autoplay`, `loop` and `controls`: how a video plays. In revealjs, it
  starts when its slide comes up, plays once and has no controls. In
  other HTML, it starts by itself, loops and has controls.

- `fig.cap`, `fig.alt`, `fig.align`, `out.width` and `out.height`: as
  for a figure. In Quarto, a chunk with a `fig-` label can be
  cross-referenced.

- `timeout`: seconds to wait for the recording. Defaults to
  `getOption("conch.timeout", Inf)`.

- `engine.path`: the vhs program. Without it, conch looks for the one
  that `options(conch.vhs = )` names, then for `vhs` on the `PATH`, then
  where Homebrew puts it.

A tape plays in real time, so recording takes at least as long as
watching. Give the chunk the option `cache: true`, and knitr records it
again only when the tape or its options change. knitr can't tell when
the session or the programs in the recording change; delete the cache
then, or cache the chunks it needs too, and name them in the option
`dependson`.

VHS needs [ffmpeg](https://ffmpeg.org). conch never publishes a
recording, even if the environment variable `VHS_PUBLISH` is set.
