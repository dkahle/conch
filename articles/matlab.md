# MATLAB

knitr has no MATLAB engine of its own. With conch loaded, every `matlab`
chunk in a document runs in one long-lived MATLAB: the variables and
functions one chunk makes are there for the chunks after it, each
statement’s output follows its code, as MATLAB shows it at its prompt,
and figures become the document’s figures.

## Setting up

You need a licensed MATLAB, and it has to start without asking for
anything. If MATLAB wants you to sign in to your MathWorks account,
start it once in a terminal (`matlab -nodisplay`) and sign in there; it
remembers, and conch can start it from then on. (If conch finds MATLAB
asking for a sign-in, it stops with an error saying so.) Then load conch
in an R chunk at the top of the document, which `include: false` can
hide:

``` r

library(conch)
```

From there on, every `matlab` chunk runs in one shared MATLAB. MATLAB
takes about half a minute to start, so the first `matlab` chunk of a
render waits for it; the rest don’t. This vignette is built that way.

No license? GNU Octave is free and runs most MATLAB code; see the
[Octave guide](https://www.kahle.io/conch/articles/octave.md) for
`octave` chunks.

## One MATLAB for the whole document

``` matlab
A = magic(4)
% A =
% 
%     16     2     3    13
%      5    11    10     8
%      9     7     6    12
%      4    14    15     1

total = sum(A(:));

total / 4
% ans =
% 
%     34
```

The next chunk finds `A` and `total` where the first left them:

``` matlab
A(2, :)
% ans =
% 
%      5    11    10     8

total
% total =
% 
%    136
```

Each statement’s output follows its code, as MATLAB shows it at its
prompt, without the blank lines it puts before and after each value; a
trailing `;` hides the value. Statements that share a line run as one,
and one that spans lines, such as a loop or a matrix written over
several lines, stays in one piece:

``` matlab
a = 1, b = 2;
% a =
% 
%      1

for k = 1:3
  fprintf('k is %d\n', k)
end
% k is 1
% k is 2
% k is 3

M = [1 2
     3 4]
% M =
% 
%      1     2
%      3     4
```

`format compact` takes out the blank lines that remain, from there on,
as it does at the prompt; `format loose` puts them back:

``` matlab
format compact
M
% M =
%      1     2
%      3     4
format loose
```

Where an R chunk would mark output with `#>`, a `matlab` chunk starts it
with `%`, MATLAB’s comment, as above, so the code and its output stay
valid MATLAB. With `comment: ""` (Quarto’s default), output appears as
it is.

## Functions and classes

A function can go anywhere in a chunk, as in a script. Code above it can
call it, and so can later chunks:

``` matlab
area(3)
% ans =
% 
%    28.2743

function a = area(r)
  % the area of a circle of radius r
  a = pi * r.^2;
end
```

``` matlab
areas = area(1:4)
% areas =
% 
%     3.1416   12.5664   28.2743   50.2655
```

A chunk can define a class, too, on its own, as a class file would:

``` matlab
classdef Counter < handle
  properties
    n = 0
  end
  methods
    function bump(obj)
      obj.n = obj.n + 1;
    end
  end
end
```

``` matlab
c = Counter();
c.bump(); c.bump();
c.n
% ans =
% 
%      2
```

A later chunk that defines a function or class of the same name replaces
it. conch keeps these in a folder of the session’s own, on MATLAB’s
path, so they last as long as the session.

## Figures

Every figure open when a chunk ends becomes one of the document’s
figures, so captions, cross-references and the other figure options work
as they do for R plots. A figure is `fig.width` by `fig.height` inches,
at `dpi`, in the format `dev` asks for (`fig-format` in Quarto): PNG,
SVG, PDF or JPEG.

Each figure shows after the last statement that ran while it was the
current figure. So a plot shows with the `title` and labels the
statements after it add, and a new `figure` takes over from there:

``` matlab
x = linspace(0, 2*pi);
plot(x, sin(x))
title('A sine wave')
```

![](matlab-unnamed-chunk-10-1.png)

``` matlab

figure
bar([3 1 4 1 5 9])
title('Some bars')
```

![](matlab-unnamed-chunk-10-2.png)

Figures close when the chunk ends, so each chunk starts with none, as R
chunks do.

## Errors and warnings

An error stops the chunk, and the render unless the chunk has
`error: true`. Then the error shows after the statement that failed,
worded as at MATLAB’s prompt, and the code after it shows without
output:

``` matlab
B = ones(2, 3);

B * B
% Error using *
% Incorrect dimensions for matrix multiplication. Check that the number of
% columns in the first matrix matches the number of rows in the second matrix. To
% operate on each element of the matrix individually, use TIMES (.*) for
% elementwise multiplication.

disp('never shown')
```

Errors in a function that a chunk defines give line numbers counted from
the top of that chunk:

``` matlab
function checkpos(v)
  if v < 0
    error('v must be nonnegative, got %d', v);
  end
end

checkpos(-2)
% Error using checkpos (line 3)
% v must be nonnegative, got -2
```

MATLAB checks a chunk’s syntax before it runs any of it, so a syntax
error anywhere means none of the chunk runs:

``` matlab
disp('this would have printed')
y = (1
% Error: Line: 2 Column: 5
% A '(' might be missing a closing ')', causing invalid syntax at end of line.
```

Warnings show where they happen, and don’t stop anything:

``` matlab
inv([1 2; 2 4])
% Warning: Matrix is singular to working precision.
% 
% ans =
% 
%    Inf   Inf
%    Inf   Inf
```

## Chunk options

Chunk options go at the top of a chunk, on lines that start with `%|`,
MATLAB’s comment. The figure chunk above starts with

``` matlab
%| fig-width: 6
%| fig-height: 4
```

Quarto rejects `#|` in a `matlab` chunk. Along with knitr’s usual
options (`eval`, `echo`, `include`, `fig-width`, …), `matlab` chunks
take:

- `session`: the session to run in. Each name is its own MATLAB, which
  takes its own half minute to start; the default is `"default"`.
- `timeout`: seconds to wait before killing a hung MATLAB. The default
  is `getOption("conch.timeout", Inf)`. For the chunk that starts a
  session, it covers the start, and then the code.
- `error`: whether an error lets the render go on.
- `engine.path`: the MATLAB to start; see below.

## From R

[`matlab_run()`](https://www.kahle.io/conch/reference/matlab_run.md)
runs code in a session from R. It prints the output, or with
`intern = TRUE` returns the lines. Figures stay open there, for the code
to save itself, or for the next chunk to show.

``` r

matlab_run("A(1, :) * 2")
#> ans =
#> 
#>     32     4     6    26

matlab_run("total", intern = TRUE)
#> [1] "total =" ""        "   136"
```

[`matlab_restart()`](https://www.kahle.io/conch/reference/zsh_restart.md)
kills a session; the next chunk or call that uses it starts a fresh
MATLAB.

## Finding MATLAB

conch starts the MATLAB that `options(conch.matlab = )` names: the
`matlab` program, or the app or folder it’s installed in, such as
`/Applications/MATLAB_R2024a.app`. Otherwise it looks for `matlab` on
the `PATH`, then for the newest release in `/Applications`
(`MATLAB_R2024a.app` and the like), then in `/usr/local/MATLAB`. A
chunk’s `engine.path` does the same for the chunk that starts a session.

## How it works

Each session is a MATLAB that conch starts with `-nodisplay` and holds
open. conch writes nothing to it until it says it’s ready, so a MATLAB
that asks for a sign-in can’t take a chunk’s code as an email address.
For each chunk, conch writes the code to a temporary file and sends
MATLAB one line that runs it. MATLAB’s own parser splits the code into
statements; the functions and classes it defines go to files on the
path, and each statement runs in the base workspace, as if it were typed
at the prompt. A marker follows each statement, and conch splits the
output at the markers. Figures are saved with `print` when the chunk
ends.

## Things to know

- **MATLAB takes about half a minute to start**, once for each session
  in a render.
- **Your `startup.m` runs**, as MATLAB has no way to skip it. conch then
  moves MATLAB to R’s working directory, the document’s folder.
- **MATLAB code can’t read input.** `input`, `keyboard`, and `pause`
  with no argument wait for a key that never comes, until the chunk’s
  `timeout`.
- **`exit` and `quit` end the session**; conch says so, and the next
  chunk gets a fresh MATLAB.
- **Sessions last as long as the R process**, as R’s own variables do.
  `quarto render` and the RStudio buttons start a new R process each
  time, so every render starts fresh. If you render repeatedly from one
  R console, call `matlab_restart(NULL)` between renders.
- **Caching saves no time.** A cached chunk shows its saved output, but
  conch runs its code again, discarding the output, so later chunks
  still see its effects. Quarto’s `freeze` works as usual.
- **Don’t cache the setup chunk.** If you turn caching on for every
  chunk, give the [`library(conch)`](https://www.kahle.io/conch/) chunk
  `cache: false`. knitr skips a cached R chunk that hasn’t changed, so
  otherwise conch may not load in a later render, and `matlab` chunks
  don’t run.
