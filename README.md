
<!-- README.md is generated from README.Rmd. Please edit that file -->

# conch <img src="man/figures/logo.png" align="right" height="138" alt="A hand raising a green conch shell" />

<!-- badges: start -->

[![R-CMD-check](https://github.com/dkahle/conch/actions/workflows/R-CMD-check.yaml/badge.svg)](https://github.com/dkahle/conch/actions/workflows/R-CMD-check.yaml)
[![unit
tests](https://github.com/dkahle/conch/actions/workflows/test-coverage.yaml/badge.svg)](https://github.com/dkahle/conch/actions/workflows/test-coverage.yaml)
[![codecov](https://codecov.io/gh/dkahle/conch/graph/badge.svg)](https://app.codecov.io/gh/dkahle/conch)
[![pkgdown](https://github.com/dkahle/conch/actions/workflows/pkgdown.yaml/badge.svg)](https://github.com/dkahle/conch/actions/workflows/pkgdown.yaml)
<!-- badges: end -->

Persistent zsh, bash, fish, Mathematica, Macaulay2, Singular, GAP, Sage,
MATLAB, Octave, Lean, Node and Ruby sessions for knitr and Quarto.

knitr’s built-in `zsh`, `bash`, `octave`, `node` and `ruby` engines
start a new process for every chunk, so nothing carries over from one
chunk to the next, and knitr has no engine at all for the other
languages here. conch gives each of them a long-lived session: every
chunk in the language runs in the same process, so the variables,
functions and definitions that one chunk sets up are there for the next.
As in R chunks, each statement’s output follows its code, and graphics
become the document’s figures. conch can also [record a
terminal](#terminal-recordings), for a slide deck or a web page.

## Installation

conch runs on macOS and Linux, and on Windows for `zsh`, `bash`,
`macaulay2` and `lean` chunks so far. Install the development version
from GitHub with:

``` r
# install.packages("pak")
pak::pak("dkahle/conch")
```

Each language needs its own program; see [Languages](#languages).

## Usage

Load conch in a hidden setup chunk. After that, every chunk in one of
conch’s languages runs in that language’s long-lived session:

```` markdown
```{r}
#| include: false
library(conch)
```

```{zsh}
name="conch"
cd /tmp
```

```{zsh}
print -r -- "hello from $name in $PWD"
```
````

This README is built with conch, so here is the real thing:

``` r
library(conch)
```

``` zsh
name="conch"
shout() { print -r -- "${(U)1}!" }
cd /tmp
```

``` zsh
shout "hello from $name"
#> HELLO FROM CONCH!

pwd
#> /tmp
```

R code can read the shells’ variables, inline as well (this shell is in
/tmp), and set them:

``` r
zsh_set(n = 3, fruits = c("apple", "fig"))

zsh_get("fruits")
#> [1] "apple" "fig"
```

``` zsh
for i in {1..$n}; do print -r -- "$i: $fruits"; done
#> 1: apple fig
#> 2: apple fig
#> 3: apple fig
```

## Terminal recordings

Some things are best shown as they happen in a terminal. A `vhs` chunk
is a script of what to type, and
[VHS](https://github.com/charmbracelet/vhs) records it:

```` markdown
```{vhs}
Set FontSize 36
Set Height 420
Type `shout "hello from $name"`
Sleep 500ms
Enter
Sleep 1s
Type "for f in $fruits; do shout $f; sleep 1; done"
Sleep 500ms
Enter
Sleep 4s
```
````

<img src="man/figures/README-recording-1.gif" alt="A terminal, where someone runs the document's shout function on a greeting, and then on each fruit in a loop."  />

The terminal starts as a copy of the document’s own shell. That’s how it
knows `shout` and `$name`, from the zsh chunks above, and `$fruits`,
which R set. With the chunk option `shell: R`, or `python`, `matlab`,
`mathematica` or `macaulay2`, it’s a copy of that language’s console
instead.

A recording is a GIF on GitHub, as here, a video in a web page, and a
picture in a PDF. In a revealjs deck, it’s a video that plays when its
slide comes up; `inst/examples/vhs.qmd` is an example. The [guide to
recordings](https://www.kahle.io/conch/articles/vhs.html) has the
details.

## Languages

| Chunks | Run in | Need | Guide |
|----|----|----|----|
| `zsh` | one zsh | zsh, which macOS includes; on Windows, the one from [MSYS2](https://www.msys2.org) | [zsh](https://www.kahle.io/conch/articles/zsh.html) |
| `bash` | one bash | bash; on Windows, the one that [Git for Windows](https://gitforwindows.org) or Rtools comes with | [bash](https://www.kahle.io/conch/articles/bash.html) |
| `fish` | one fish | [fish](https://fishshell.com), which is free; not on Windows | [fish](https://www.kahle.io/conch/articles/fish.html) |
| `mathematica`, `wolfram` | one Wolfram kernel | Mathematica, or the free [Wolfram Engine](https://www.wolfram.com/engine/) | [Mathematica](https://www.kahle.io/conch/articles/mathematica.html) |
| `macaulay2`, `m2` | one M2 | [Macaulay2](https://macaulay2.com/Downloads/), which is free; on Windows, in WSL | [Macaulay2](https://www.kahle.io/conch/articles/macaulay2.html) |
| `singular` | one Singular | [Singular](https://www.singular.uni-kl.de), which is free; not tested on Windows | [Singular](https://www.kahle.io/conch/articles/singular.html) |
| `gap` | one GAP | [GAP](https://www.gap-system.org) 4.12 or later, which is free; not on Windows | [GAP](https://www.kahle.io/conch/articles/gap.html) |
| `sage` | one Sage | [Sage](https://www.sagemath.org), which is free; on Windows, only with R in WSL | [Sage](https://www.kahle.io/conch/articles/sage.html) |
| `matlab` | one MATLAB | a licensed MATLAB | [MATLAB](https://www.kahle.io/conch/articles/matlab.html) |
| `octave` | one GNU Octave | [Octave](https://octave.org), which is free, and a display or gnuplot for figures; not tested on Windows | [GNU Octave](https://www.kahle.io/conch/articles/octave.html) |
| `lean`, `lean4` | one Lean 4, with a Lake project’s packages such as Mathlib | [Lean](https://lean-lang.org/install/) 4.25 or later, which is free | [Lean](https://www.kahle.io/conch/articles/lean.html) |
| `node` | one Node | [Node](https://nodejs.org) 20.12 or later, which is free; not tested on Windows | [Node](https://www.kahle.io/conch/articles/node.html) |
| `ruby` | one Ruby | [Ruby](https://www.ruby-lang.org) 2.6 or later, which is free, and which macOS includes; not tested on Windows | [Ruby](https://www.kahle.io/conch/articles/ruby.html) |
| `vhs` | a recorded copy of the zsh, bash or fish session, or of R, Python, MATLAB, Mathematica or Macaulay2 | [VHS](https://github.com/charmbracelet/vhs) and ffmpeg, which are free; not tested on Windows | [Terminal recordings](https://www.kahle.io/conch/articles/vhs.html) |

Each guide, also a vignette (`vignette("matlab", package = "conch")`),
goes through one language’s chunks in detail: how their output prints,
figures, errors, the chunk options they add, running code from R, and
what to know. `inst/examples` has a complete Quarto document for each
language.

Pandoc colors zsh, bash, GAP, MATLAB, Octave, Node and Ruby code on its
own, and conch has it color Sage code as Python. It has no grammar for
fish, Lean, Macaulay2 or Singular, and its Mathematica one colors most
of your symbols as built-in functions, so conch comes with a grammar for
each: `fish_syntax()`, `lean_syntax()`, `macaulay2_syntax()`,
`mathematica_syntax()` and `singular_syntax()` say how to use them.

Colors that programs print in `zsh`, `bash` and `fish` chunks show in
HTML pages, slides and PDFs. Most programs only print them to a
terminal; the chunk option `colors: true` asks for them anyway. The
[bash guide](https://www.kahle.io/conch/articles/bash.html#colors) has
the details.

## Chunk options

Alongside knitr’s usual ones (`eval`, `echo`, `include`, `collapse`,
`results`, …), every one of conch’s chunks takes:

- `session`: the session to run in. Each name is a separate process; the
  default is `"default"`.
- `timeout`: seconds to wait before killing a hung session. The default
  is `getOption("conch.timeout", Inf)`.
- `error`: whether a failure lets the render go on. As with knitr’s
  shell engines, it stops the render unless `error: true`.
- `engine.path`: the program to start, such as `/opt/homebrew/bin/bash`.
  Options such as `conch.bash` and `conch.matlab` set the default for
  every chunk.

## Sessions

- **Sessions last as long as the R process**, as R’s own variables do.
  `quarto render` and the RStudio buttons start a new R process each
  time, so every render starts fresh. If you render repeatedly from one
  R console, start the sessions over between renders with
  `zsh_restart(NULL)`, `bash_restart(NULL)`, `fish_restart(NULL)`,
  `mathematica_restart(NULL)`, `macaulay2_restart(NULL)`,
  `singular_restart(NULL)`, `gap_restart(NULL)`, `sage_restart(NULL)`,
  `matlab_restart(NULL)`, `octave_restart(NULL)`, `lean_restart(NULL)`,
  `node_restart(NULL)` and `ruby_restart(NULL)`.
- **A bash or zsh session can run somewhere else**, on another computer
  over ssh, or in a container. In the setup chunk, give conch the
  command that starts a bash there, such as
  `bash_connect(c("ssh", "me@cluster", "bash"), session = "cluster")`.
  Every chunk with `session: cluster` then runs there. The [bash
  guide](https://www.kahle.io/conch/articles/bash.html#on-another-computer-or-in-a-container)
  has the details.
- **Caching saves no time.** A cached chunk shows its saved output, but
  conch runs its code again, discarding the output, so later chunks
  still see its effects. (A `vhs` chunk is the exception: `cache: true`
  keeps its recording.) Quarto’s `freeze` works as usual.
- **Don’t cache the setup chunk.** If you turn caching on for every
  chunk, give the `library(conch)` chunk `cache: false`. knitr skips a
  cached R chunk that hasn’t changed, so otherwise conch may not load in
  a later render: `zsh`, `bash`, `octave`, `node` and `ruby` chunks then
  fall back to knitr’s own engines, a new process for each chunk, and
  the other languages’ chunks don’t run.
- **RStudio can run one chunk at a time**, with the chunk’s Run button.
  The output shows below the chunk, and later chunks see its effects.
  Run the chunk with `library(conch)` first, and keep “Chunk Output
  Inline” on in the gear menu: with output in the console, RStudio only
  runs R and Python chunks. Stopping a chunk ends its session.
- **Positron’s Run Cell doesn’t know most of conch’s languages**, and
  sends `bash` chunks to a terminal. Use `run_chunk()` there: it runs
  the chunk at the cursor, and shows the output in the console, figures
  in the Plots pane and recordings in the Viewer. It runs R chunks too,
  so one key does for the whole document; `?run_chunk` shows how to set
  one.

## Sweave (`.Rnw`) documents

conch’s chunks work in LaTeX documents too, as long as knitr weaves
them; R’s own Sweave runs only R code. (In RStudio, set “Weave Rnw files
using” to knitr; a vignette needs `%\VignetteEngine{knitr::knitr}`.) A
chunk names its language with the `engine` option, and takes the others
as usual:

``` latex
<<engine='zsh'>>=
cd /tmp
@

<<engine='macaulay2', form='tex'>>=
gens gb I
@
```

knitr colors code other than R with the
[highlight](https://gitlab.com/saalen/highlight) program
(`brew install highlight`), and shows code in a language it doesn’t know
plain. Without highlight, knitr prints an error for each piece of code
and shows it plain; `highlight = FALSE` on those chunks quiets that.
`inst/examples/demo.Rnw` is a complete example document.

## How it works

Each session is a process that conch starts and holds open. For each
chunk, conch writes the code to a temporary file and has the session run
it, with a marker printed after each statement, and splits the output at
the markers. The language’s own parser decides where each statement
starts and ends, so code that spans several lines stays together. The
guides have the details for each language.

## Similar projects

knitr already keeps Python and Julia chunks in one long-lived session,
through [reticulate](https://rstudio.github.io/reticulate/) and
[JuliaCall](https://github.com/JuliaInterop/JuliaCall); conch does the
same for its languages. Other ways to run them in a document:

| Project | Runs through | Languages | Sessions | With R chunks | Output |
|----|----|----|----|----|----|
| conch | knitr | zsh, bash, fish, Mathematica, Macaulay2, Singular, GAP, Sage, MATLAB, Octave, Lean, Node, Ruby | one per language, or as many as you name, here or on another computer | yes, and R can read and set shell variables | each statement’s output after its code; figures; recordings of a terminal |
| knitr’s own engines | knitr | bash, zsh, sh and others | a new process for each chunk | yes | the chunk’s output after all its code |
| [quarto-term](https://github.com/jeroenjanssens/quarto-term) | a Quarto extension | any shell or REPL: zsh, bash, fish, Python, R, Node, DuckDB, … | one per document | yes, as `{.term}` cells | a terminal’s screen, with its colors and full-screen programs; recordings |
| [knitractive](https://github.com/jeroenjanssens/knitractive) | knitr, through tmux | any shell or REPL you set up | long-lived | yes | a terminal’s screen; experimental |
| [runr](https://github.com/yihui/runr) | knitr, through sockets | bash, Julia, Python, Ruby | long-lived | yes | text; experimental |
| Jupyter kernels: [bash](https://github.com/takluyver/bash_kernel), [zsh](https://github.com/dan-oak/zsh-jupyter-kernel), [Wolfram](https://github.com/WolframResearch/WolframLanguageForJupyter), [Macaulay2](https://github.com/rz137/Macaulay2-Jupyter-Kernel), [GAP](https://github.com/gap-packages/JupyterKernel), [MATLAB](https://github.com/allefeld/mkernel), [Ruby](https://github.com/SciRuby/iruby), [Lean](https://pypi.org/project/lean4-jupyter/) | Quarto’s Jupyter engine | one per kernel | one per document | no: a document runs either knitr or one kernel | depends on the kernel; not all of them work with Quarto yet |
| [Verso](https://github.com/leanprover/verso) | its own Lean build | Lean |  | no | proof states, plus hovers and links on every name |

Each does something conch doesn’t: quarto-term drives any shell or REPL,
on Windows too, and runs every cell in a real terminal; a Jupyter kernel
also works in notebooks; and Verso’s Lean documents link every name, as
Lean’s own manuals do.

## Acknowledgments

This work was supported in part by a grant of access to OpenAI models
through the ChatGPT for Academic Researchers program.
