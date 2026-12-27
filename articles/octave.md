# GNU Octave

GNU Octave is free, and runs most of MATLAB’s language. knitr’s own
`octave` engine starts a new Octave for every chunk. With conch loaded,
every `octave` chunk in a document runs in one long-lived Octave: the
variables and functions one chunk makes are there for the chunks after
it, each statement’s output follows its code, as Octave shows it at its
prompt, and figures become the document’s figures.

## Setting up

You need [Octave](https://octave.org/download). Load conch in an R chunk
at the top of the document, which `include: false` can hide:

``` r

library(conch)
```

From there on, every `octave` chunk runs in one shared Octave, which
starts in a second or two.

## One Octave for the whole document

``` octave
A = magic(4)
#> A =
#> 
#>    16    2    3   13
#>     5   11   10    8
#>     9    7    6   12
#>     4   14   15    1

total = sum(A(:));

total / 4
#> ans = 34
```

The next chunk finds `A` and `total` where the first left them:

``` octave
A(2, :)
#> ans =
#> 
#>     5   11   10    8

total
#> total = 136
```

Each statement’s output follows its code, without the blank lines that
Octave puts before and after a matrix; a trailing `;` hides the value.
Statements that share a line run as one, and one that spans lines stays
in one piece. Octave’s own parser finds where statements end, so what
MATLAB doesn’t know works too:

``` octave
a = 1, b = 2;
#> a = 1

do
  a += b;   # Octave's operator, comment and loop
until a > 6

a
#> a = 7
```

## Functions and classes

A function can go anywhere in a chunk. Code above it can call it, as in
MATLAB, and so can later chunks:

``` octave
area(3)
#> ans = 28.274

function a = area(r)
  # the area of a circle of radius r
  a = pi * r.^2;
endfunction
```

``` octave
areas = area(1:4)
#> areas =
#> 
#>     3.1416   12.5664   28.2743   50.2655
```

A chunk can define a class, on its own, as a class file would. Octave
can’t replace a class while it runs, so to change one, restart the
session.

## Figures

Every figure open when a chunk ends becomes one of the document’s
figures, so captions, cross-references and the other figure options work
as they do for R plots. A figure is `fig.width` by `fig.height` inches,
at `dpi`, in the format `dev` asks for (`fig-format` in Quarto): PNG,
SVG, PDF or JPEG.

Each figure shows after the last statement that ran while it was the
current figure. So a plot shows with the `title` and labels the
statements after it add, and a new `figure` takes over from there:

``` octave
x = linspace(0, 2*pi);
plot(x, sin(x))
title('A sine wave')
```

![](octave-unnamed-chunk-7-1.png)

``` octave

figure
bar([3 1 4 1 5 9])
title('Some bars')
```

![](octave-unnamed-chunk-7-2.png)

Octave draws without opening windows, but it needs one of two things:

- a display: the screen of the computer you’re logged in at, or on a
  Linux server, a virtual one (`xvfb-run quarto render`); or
- [gnuplot](http://www.gnuplot.info), which needs no display. Octave’s
  gnuplot figures look plainer.

PDF figures, and all of gnuplot’s but SVG, also need
[Ghostscript](https://ghostscript.com).

## Errors and warnings

An error stops the chunk, and the render unless the chunk has
`error: true`. Then the error shows after the statement that failed, and
the code after it shows without output:

``` octave
B = ones(2, 3);

B * B
#> error: operator *: nonconformant arguments (op1 is 2x3, op2 is 2x3)

disp('never shown')
```

Line numbers count from the top of the chunk that the code is in:

``` octave
function checkpos(v)
  if v < 0
    error('v must be nonnegative, got %d', v);
  end
end

checkpos(-2)
#> error: v must be nonnegative, got -2
#> error: called from
#>     checkpos at line 3 column 5
```

Octave checks a chunk’s syntax before it runs any of it, so a syntax
error anywhere means none of the chunk runs:

``` octave
disp('this would have printed')
y = 1)
#> error: syntax error near line 2, column 6
#> 
#> >>> y = 1)
#>          ^
```

Warnings show where they happen, and don’t stop anything:

``` octave
inv([1 2; 2 4])
#> warning: matrix singular to machine precision
#> ans =
#> 
#>       Inf      Inf
#>       Inf      Inf
```

## MATLAB documents without MATLAB

To run the `matlab` chunks of a document in Octave, say so where you
load conch:

``` r

library(conch)
knitr::knit_engines$set(matlab = eng_octave)
```

That shows whether the code runs, without a license, but Octave prints
values in a form of its own, and has only some of MATLAB’s functions and
few of its toolboxes. (Octave’s packages stand in for some of those:
`pkg load statistics` loads one that you’ve installed.)

## Chunk options

Along with knitr’s usual options (`eval`, `echo`, `include`,
`fig-width`, …), `octave` chunks take these. They go at the top of a
chunk, on lines that start with `#|`:

- `session`: the session to run in. Each name is its own Octave; the
  default is `"default"`.
- `timeout`: seconds to wait before killing a hung Octave. The default
  is `getOption("conch.timeout", Inf)`.
- `error`: whether an error lets the render go on.
- `engine.path`: the Octave to start; see below.

## From R

[`octave_run()`](https://www.kahle.io/conch/reference/octave_run.md)
runs code in a session from R. It prints the output, or with
`intern = TRUE` returns the lines. Figures stay open there, for the code
to save itself, or for the next chunk to show.

``` r

octave_run("A(1, :) * 2")
#> ans =
#> 
#>    32    4    6   26

octave_run("total", intern = TRUE)
#> [1] "total = 136"
```

[`octave_restart()`](https://www.kahle.io/conch/reference/zsh_restart.md)
kills a session; the next chunk or call that uses it starts a fresh
Octave.

## Finding Octave

conch starts the Octave that `options(conch.octave = )` names: the
`octave` program, or the folder it’s installed in. Otherwise it looks
for `octave`, then `octave-cli`, on the `PATH`, then in the usual
places. A chunk’s `engine.path` does the same for the chunk that starts
a session.

## How it works

Each session is an Octave that conch starts with `--no-gui` and holds
open. For each chunk, conch writes the code to a temporary file and
sends Octave one line that runs it. To find where statements end, conch
has Octave’s parser try the code line by line, inside an `if` that never
runs. Each statement then runs in the base workspace, as if it were
typed at the prompt. A marker follows each one, and conch splits the
output at the markers. Figures are saved with `print` when the chunk
ends.

## Things to know

- **Your `.octaverc` doesn’t run**, so a document renders the same on
  any machine.
- **Octave code can’t read input.** `input`, `keyboard`, and `pause`
  with no argument are errors.
- **`exit` and `quit` end the session**; conch says so, and the next
  chunk gets a fresh Octave. `return` ends only the chunk.
- **`clear all` deletes the functions** that chunks defined, too, as at
  Octave’s prompt.
- **`#` starts a comment**, so with knitr’s `##` or `#>`, a chunk’s code
  and output stay valid Octave.
- **Sessions last as long as the R process**, as R’s own variables do.
  `quarto render` and the RStudio buttons start a new R process each
  time, so every render starts fresh. If you render repeatedly from one
  R console, call `octave_restart(NULL)` between renders.
- **Caching saves no time.** A cached chunk shows its saved output, but
  conch runs its code again, discarding the output, so later chunks
  still see its effects. Quarto’s `freeze` works as usual.
- **Don’t cache the setup chunk.** If you turn caching on for every
  chunk, give the [`library(conch)`](https://www.kahle.io/conch/) chunk
  `cache: false`. knitr skips a cached R chunk that hasn’t changed, so
  otherwise conch may not load in a later render, and `octave` chunks go
  back to knitr’s own engine.
