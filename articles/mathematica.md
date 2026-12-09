# Mathematica

knitr has no Mathematica engine of its own. With conch loaded, every
`mathematica` chunk in a document runs in one long-lived Wolfram kernel:
the definitions one chunk makes are there for the chunks after it, each
expression’s result follows its code, as in a notebook, and graphics
become the document’s figures.

## Setting up

You need a licensed Wolfram kernel: Mathematica’s, or the free [Wolfram
Engine](https://www.wolfram.com/engine/)’s (activate it once with
`wolframscript`). With a network license, the license server has to be
reachable whenever the kernel starts. Then load conch in an R chunk at
the top of the document, which `include: false` can hide:

``` r

library(conch)
```

From there on, every `mathematica` chunk runs in one shared kernel. This
vignette is built that way.

## One kernel for the whole document

``` mathematica
f[x_] := x^2 + 1
squares = Table[f[k], {k, 5}];

f[3]
(* 10 *)
```

``` mathematica
squares
(* {2, 5, 10, 17, 26} *)

Print["f[10] is ", f[10]]
(* f[10] is 101 *)
```

A trailing `;` hides a result, as in a notebook, and `Print` output
shows where it happens. `%` and `Out[n]` refer to the code’s own
results, from chunk to chunk too:

``` mathematica
6 7
(* 42 *)

% + 1
(* 43 *)
```

## How results print

By default each result prints in InputForm, on one line that you can
paste back into Mathematica:

``` mathematica
Solve[a x^2 + b x + c == 0, x]
(* {{x -> (-b - Sqrt[b^2 - 4*a*c])/(2*a)}, {x -> (-b + Sqrt[b^2 - 4*a*c])/(2*a)}} *)
```

The `form` chunk option picks another way: `output`, the text kernel’s
2D layout, or `tex`, typeset as display math.

``` mathematica
Series[Sin[x]/x, {x, 0, 8}]
(*      2    4      6       8
       x    x      x       x          9
   1 - -- + --- - ---- + ------ + O[x]
       6    120   5040   362880 *)
```

``` mathematica
Integrate[1/(x^3 + 1), x]
```

\\ -\frac{1}{6} \log \left(x^2-x+1\right)+\frac{1}{3} \log
(x+1)+\frac{\tan ^{-1}\left(\frac{2 x-1}{\sqrt{3}}\right)}{\sqrt{3}} \\

`options(conch.mathematica.form = "output")`, say, in the setup chunk
changes the default for every chunk.

A result that asks to be shown a particular way shows that way in any
form: one in a form wrapper, such as `MatrixForm` or `Short`, or a
layout, such as `Grid`.

``` mathematica
{{1, 2}, {3, 4}} // MatrixForm
(* 1   2
   
   3   4 *)

Short[Range[100]]
(* {1, 2, 3, 4, 5, 6, 7, 8, 9, 10, <<85>>, 96, 97, 98, 99, 100} *)
```

Objects that a notebook shows as a summary box, such as an
`InterpolatingFunction` or a `SparseArray`, print as their one-line
summary instead of their whole InputForm:

``` mathematica
sol = NDSolve[{y'[t] == -y[t], y[0] == 1}, y, {t, 0, 1}]
(* {{y -> InterpolatingFunction[{{0., 1.}}, <>]}} *)

y[1] /. First[sol]
(* 0.36787945780186754 *)
```

Where an R chunk would mark output with `#>`, a `mathematica` chunk
writes it as a `(* ... *)` comment, as above, so the code and its output
stay valid Wolfram Language. With `comment: ""` (Quarto’s default),
output appears as it is.

## Messages and errors

Messages appear where they happen, as warnings do in R chunks, and don’t
stop the render:

``` mathematica
1/0
(* Power::infy: Infinite expression 0^(-1) encountered.
   ComplexInfinity *)
```

A syntax error, or an `Abort[]`, stops the chunk, and the render unless
the chunk has `error: true`. The code after it doesn’t run.

``` mathematica
g[x]]
(* ToExpression::sntx: Invalid syntax in or before "g[x]] ".
                                                         ^ *)
```

## Graphics

Graphics (`Plot`, `Graphics`, `Image`, …) become figures, so captions,
cross-references and the other figure options work as they do for R
plots. A figure is `fig.width` inches wide, at `dpi`, and as tall as the
graphic’s own `AspectRatio` makes it. Figures are light, as R’s are,
even when the computer is in dark mode.

``` mathematica
Plot[Sin[x], {x, 0, 2 Pi}]
```

![A sine wave, drawn by
Mathematica.](mathematica-unnamed-chunk-12-1.png)

A sine wave, drawn by Mathematica.

A list of graphics makes one figure each. Any other result that holds
graphics, such as a `Grid` of plots, makes one figure of the whole
thing, scaled to `fig.width`; a `Manipulate` shows its first frame.

``` mathematica
Grid[{{Plot[Sin[x], {x, 0, 2 Pi}], Plot[Cos[x], {x, 0, 2 Pi}]}}]
```

![](mathematica-unnamed-chunk-13-1.png)

The format comes from `dev` (`fig-format` in Quarto): PNG, SVG, PDF or
JPEG. The kernel exports graphics with the Wolfram front end, which it
starts the first time, so the first figure takes a few seconds.

## `wolfram` chunks

`wolfram` chunks are the same as `mathematica` ones, under the name that
Positron and VS Code give the language, and they share their kernel:

``` wolfram
f[5]
(* 26 *)
```

## From R

[`mathematica_run()`](https://www.kahle.io/conch/reference/mathematica_run.md)
runs code in a session from R. It prints the output, or with
`intern = TRUE` returns the lines; graphics print as `-Graphics-` there.
It takes `form` too.

``` r

mathematica_run("f[4]")
#> 17

mathematica_run("Plot[x, {x, 0, 1}]", intern = TRUE)
#> [1] "-Graphics-"
```

[`mathematica_restart()`](https://www.kahle.io/conch/reference/zsh_restart.md)
kills a session; the next chunk or call that uses it starts a fresh
kernel.

## Finding the kernel

conch starts the kernel that `options(conch.mathematica = )` names (the
kernel itself, or the app or folder it’s installed in). Otherwise it
uses the kernel that WolframScript is set up for, then `WolframKernel`,
`wolfram` or `math` on the `PATH`, then the usual install locations,
Wolfram Engine’s included, newest version first. A chunk’s `engine.path`
does the same for the chunk that starts a session.

## Chunk options

Along with knitr’s usual ones (`eval`, `echo`, `include`, `collapse`,
`results`, …), `mathematica` chunks take:

- `form`: how results print, `"input"`, `"output"` or `"tex"`, as above.
- `session`: the session to run in. Each name is its own kernel; the
  default is `"default"`.
- `timeout`: seconds to wait before killing a hung kernel. The default
  is `getOption("conch.timeout", Inf)`.
- `error`: whether a syntax error or an abort lets the render go on.
- `engine.path`: the kernel to start, as above.

## Colored code

Pandoc, which colors the code in R Markdown and Quarto documents, has
its own grammar for Mathematica, but it matches names without regard to
case, so most of your own symbols, such as `f` and `x`, show as built-in
functions, and it leaves `wolfram` chunks without colors. conch comes
with a grammar that colors as a notebook does once its code has run:
pattern names (`x_`) and slots (`#`) stand out, and so do comments and
strings, while symbols, numbers and operators stay plain.
[`mathematica_syntax()`](https://www.kahle.io/conch/reference/mathematica_syntax.md)
gives its path. In R Markdown, pass it to pandoc in the output format’s
options, as this vignette does:

``` yaml
output:
  html_document:
    pandoc_args: !expr c("--syntax-definition", conch::mathematica_syntax())
```

Quarto’s options can’t run R, so copy the file next to the document
once, with `file.copy(conch::mathematica_syntax(), ".")`, and name it
there:

``` yaml
syntax-definitions:
  - mathematica.xml
```

The output conch puts in a chunk is a `(* ... *)` comment, so it’s
colored as one.

## How it works

Each session is a kernel that conch starts with `-noinit -noprompt` and
holds open, with conch’s own code loaded. For each chunk, conch writes
the code to a temporary file and sends the kernel one line that runs it.
The kernel splits the code into expressions by the text kernel’s own
rule (an expression ends at the first line where the code so far is
complete), evaluates them one at a time, prints each result in the
chunk’s form, and exports graphics to files. It writes a marker after
each expression, and conch splits the output at the markers.

## Things to know

- **The kernel starts with `-noinit`**, so your `init.m` doesn’t run. It
  needs its license each time it starts, so with a network license, the
  license server has to be reachable, or the chunk fails with a license
  error.
- **InputForm is long.** Apart from the summary objects above, big
  results print in full, as InputForm always does; end the line with
  `;`, or wrap the result in `Short`.
- **`Quit[]` ends the session**, as `exit` does for a shell; conch says
  so, and the next chunk gets a fresh kernel.
- **Sessions last as long as the R process**, as R’s own variables do.
  `quarto render` and the RStudio buttons start a new R process each
  time, so every render starts fresh. If you render repeatedly from one
  R console, call `mathematica_restart(NULL)` between renders.
- **Caching saves no time.** A cached chunk shows its saved output, but
  conch runs its code again, discarding the output, so later chunks
  still see its effects. Quarto’s `freeze` works as usual.
- **Don’t cache the setup chunk.** If you turn caching on for every
  chunk, give the [`library(conch)`](https://www.kahle.io/conch/) chunk
  `cache: false`. knitr skips a cached R chunk that hasn’t changed, so
  otherwise conch may not load in a later render, and `mathematica`
  chunks don’t run.
