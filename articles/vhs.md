# Terminal recordings

Some things are best shown as they happen in a terminal: a progress bar,
a program that fills the screen, a command as someone types it. With
conch loaded, a `vhs` chunk records one. The chunk is a script of what
to type, for [VHS](https://github.com/charmbracelet/vhs), and the
recording becomes the chunk’s figure: a video in a web page or a
revealjs deck, a GIF on GitHub, a picture in a PDF. The terminal starts
as a copy of the document’s own `zsh`, `bash` or `fish` session, or of
its R, Python, MATLAB, Mathematica or Macaulay2, so it knows what the
chunks before it set up.

## Setting up

VHS is free. On a Mac, Homebrew installs it, and the
[ffmpeg](https://ffmpeg.org) it needs to make videos:

``` sh
brew install vhs
```

Elsewhere, get it from [its releases
page](https://github.com/charmbracelet/vhs/releases), and ffmpeg from
your system’s packages. (Before version 2, VHS also needs
[ttyd](https://github.com/tsl0922/ttyd).) Then load conch in an R chunk
at the top of the document, which `include: false` can hide:

``` r

library(conch)
```

## A first recording

A script for VHS is called a tape. Each line is one command: `Type` some
text, press `Enter`, `Sleep` while the viewer reads.

``` vhs
Type "echo 'hello from a terminal'"
Sleep 500ms
Enter
Sleep 2s
```

There are commands for the other keys (`Tab`, `Up`, `Ctrl+C`), for
waiting until something shows on the screen (`Wait+Screen /done/`), and
for doing things off camera (`Hide` and `Show`); [VHS’s own
guide](https://github.com/charmbracelet/vhs#vhs-command-reference) lists
them all. A tape for conch needs no `Output` line, as conch picks the
file.

A reader seldom needs to see the tape; `echo: false` leaves it out.

## In a slide deck

In a revealjs deck, the video starts when its slide comes up, plays once
and stops on its last screen, with no controls in the way:

```` markdown
## The demo

```{vhs}
#| echo: false
Type "make"
Enter
Wait+Screen /done/
Sleep 2s
```
````

The recording is 1600 by 800 pixels with large text, to read well from
the back of a room and stay sharp on a projector. In any other web page
it starts by itself, repeats, and has controls. The chunk options
`autoplay`, `loop` and `controls`, each `true` or `false`, change that.
Videos have no sound.

`inst/examples/vhs.qmd` is a complete deck.

## It starts where the document is

Here the document’s shell gets a function and a variable:

``` bash
name=conch
rainbow() {
  for i in 31 33 32 36 34 35; do printf '\033[%sm%s ' "$i" "$1"; done
  printf '\033[0m\n'
}
```

The terminal knows both, though nothing in the tape says so:

``` vhs
Type "rainbow $name"
Sleep 500ms
Enter
Sleep 2s
```

It has the session’s folder, variables, functions, aliases, and the
options that change what code means, such as `nullglob`. It leaves out
the prompt, which is VHS’s, and options such as `set -e`, which would
end the recording at the first command that fails. It’s a copy, so
nothing that the tape does changes the session.

If the document has a session of only one of the three shells, that’s
the one that a recording copies; with more than one, or none, it’s bash.
A `Set Shell zsh` in the tape, or the chunk option `shell: zsh`, says
otherwise, and `session` names a session other than the default one. For
what VHS can run but conch has no session of, such as `Set Shell nu`,
the terminal starts fresh.

## Recording R

`shell: R` records an R console instead. It too starts where the
document is. Here an R chunk fits a model:

``` r

fit <- lm(mpg ~ wt, data = mtcars)
```

and the console in the recording has it:

``` vhs
Set Height 400
Type "coef(fit)"
Sleep 500ms
Enter
Sleep 1s
Type "predict(fit, data.frame(wt = 3))"
Sleep 500ms
Enter
Sleep 2s
```

It’s a copy of the document’s R: its folder, its objects, its random
seed, the packages it has attached (but conch itself), and the options
that change results or how they print, such as `digits`. Lines are as
wide as the recording, not the document. Nothing that the tape does
changes the document’s own objects.

A few things can’t be copied. An object that only works in the R that
made it, such as a database connection, has to be made again in the
tape, perhaps between `Hide` and `Show`. A plot doesn’t show, as a
terminal has nowhere to draw it; that’s a job for an R chunk.

## Recording Python

`shell: python` records a Python console. If the document has Python
chunks, which knitr runs with
[reticulate](https://rstudio.github.io/reticulate/), the console is the
same Python, virtual environment and all, and starts as a copy of it:

```` markdown
```{python}
import numpy as np
def area(r):
    return np.pi * r**2
```

```{vhs}
#| shell: python
Type "area(np.array([1, 2, 3]))"
Sleep 500ms
Enter
Sleep 2s
```
````

It has the variables, functions, classes and imported modules of the
chunks before it, their folder, `sys.path` and environment variables,
the state of `random` and `numpy.random`, and how numpy and pandas
print, but for the width, which is the recording’s. The document’s
functions see what the tape changes, and nothing it does changes the
document’s Python.

Generators, locks, open files and connections can’t be copied, nor can
an object that holds one; conch warns about each, and the tape can make
them again, perhaps between `Hide` and `Show`. A cache from
`functools.lru_cache` starts out empty. `r`, reticulate’s way to the
document’s R, isn’t there. A plot doesn’t show.

Without Python chunks, or without reticulate, the console is a new
`python3`, or the Python that the environment variable
`RETICULATE_PYTHON` names. From Python 3.13 on, the console has Python’s
own colors. Before that, its prompt has the color of the shells’ one,
unless Python edits lines with libedit, as Apple’s Python and
python.org’s for macOS do: then the prompt is plain. A recording neither
shows nor adds to your Python history, and doesn’t run your
`PYTHONSTARTUP` file.

## Recording MATLAB

`shell: matlab` records MATLAB in a terminal, as a copy of the
document’s MATLAB session (or of the one that `session` names):

```` markdown
```{matlab}
A = magic(4);
```

```{vhs}
#| shell: matlab
#| cache: true
Type "A(2, :)"
Sleep 500ms
Enter
Sleep 2s
```
````

The copy has the session’s variables, global ones too, the functions and
classes that chunks define, its folder and path, its random state, its
`format`, the warnings it has turned off, and the Symbolic Math
Toolbox’s `digits` and assumptions. The session itself doesn’t change. A
warning names what couldn’t be copied, such as a Java object. An open
file or a database connection has to be opened again in the tape, and a
function’s `persistent` variables start over. Without a session, MATLAB
starts fresh in the document’s folder.

MATLAB takes about half a minute to start, off camera, for every
recording, so `cache: true` helps here. No figure windows open. This
doesn’t work on Windows, where MATLAB doesn’t run in a terminal.

## Recording Mathematica

`shell: mathematica` (or `wolfram`) records the kernel’s text console,
with its `In[1]:=` prompts, starting where the document’s session is:

```` markdown
```{vhs}
#| shell: mathematica
Type "Integrate[f[x], x]"
Sleep 500ms
Enter
Wait+Screen /Out/
Sleep 2s
```
````

It has the session’s folder, definitions, attributes, loaded packages
and random state, changed options such as `SetOptions[Plot, ...]`, and
settings such as `$Assumptions`. The prompt starts from 1, but `%` is
the document’s last result. The earlier `In[n]` and `Out[n]` aren’t
there. Without a session, it’s a new console, and like the document’s
own it doesn’t read your `init.m`.

- **It needs a kernel of its own**, while the document’s still runs. A
  license often allows two at a time, and an open notebook counts as
  one. If there’s no room, the chunk says so rather than recording an
  empty terminal; `mathematica_restart("name")` ends a session that’s
  done.
- **Some things can’t be copied**: an open file, link or process,
  changes to built-in functions after `Unprotect`, and the state of a
  random generator like `"MersenneTwister"` (the default one’s is fine).
  A warning names them. A package is loaded again, so what the document
  changed inside one is lost.
- **Graphics print as `-Graphics-`**, as in any text console. A plot is
  a job for a `mathematica` chunk.
- **The console has no colors and no line editing**, so arrow keys show
  as codes: type what you want to be seen.

## Recording Macaulay2

`shell: macaulay2`, or `shell: m2`, records a Macaulay2 console,
starting where the document’s `macaulay2` session is. Here a chunk makes
an ideal:

``` macaulay2
R = QQ[x, y, z]
-- o1 = R
-- 
-- o1 : PolynomialRing
I = ideal(x^2 - y*z, x*y - z^2)
--              2               2
-- o2 = ideal (x  - y*z, x*y - z )
-- 
-- o2 : Ideal of R
```

and the console has it. The prompts go on from the document’s numbers
too, so `o2` means there what it means here:

``` vhs
Set Height 700
Type "o2"
Sleep 500ms
Enter
Sleep 1s
Type "gens gb I"
Sleep 500ms
Enter
Sleep 2s
```

Macaulay2 can’t save what it has in memory, so the recording gets its
copy by running the session’s code again, off camera: every chunk so
far, and what
[`macaulay2_run()`](https://www.kahle.io/conch/reference/macaulay2_run.md)
ran. That gives the same rings, ideals, functions, packages, folder and
random numbers. It also means that:

- **Slow chunks take their time again.** To leave them out, give the
  recording a session of its own: a chunk with `session: demo` and
  `include: false` that sets up only what the tape needs, and
  `session: demo` in the `vhs` chunk. Code that takes far longer than it
  did the first time (a minute, plus three times as long) is stopped,
  with a warning.
- **What code does outside Macaulay2, it does again**, such as writing a
  file or running a program. If a chunk then stops at an error that
  wasn’t there before, or no longer stops at one that was, you get a
  warning.
- **An error in a function from a chunk** names the temporary file that
  conch ran the chunk from.

As in the document, an error doesn’t start Macaulay2’s debugger.

## Other consoles

For any other program, start it in the tape, off camera:

```` markdown
```{vhs}
Hide
Type "sqlite3 penguins.db"
Enter
Wait+Screen /sqlite>/
Ctrl+L
Show
Type "SELECT count(*) FROM penguins;"
Enter
Sleep 2s
```
````

## Formats

The default is an MP4 video in web pages and revealjs, a picture of the
last screen in PDF, and a GIF everywhere else, such as GitHub’s
markdown, Word and PowerPoint. `format` picks another: `mp4`, `webm`,
`gif` or `png`. As a picture, a recording is a way to show a screen just
as it looks:

``` vhs
Set Height 300
Type "rainbow still"
Enter
Sleep 500ms
```

![A terminal where rainbow has printed the word still in six
colors.](vhs-still-1.png)

## The look

`Set` lines at the top of a tape choose the theme, the size and the
rest; [VHS lists them](https://github.com/charmbracelet/vhs#settings).
`vhs themes` prints the names of its themes.

``` vhs
Set Theme "Dracula"
Set FontSize 30
Set Height 300
Set WindowBar Colorful
Type "rainbow Dracula"
Enter
Sleep 2s
```

Programs show their colors, as in any terminal, even if `NO_COLOR` is
set where you render. `ls`, `grep` and `diff` only do so when asked, so
a `zsh` or `bash` recording asks them, unless your session has its own
alias or function by that name. A `fish` recording gets fish’s default
colors for what you type, unless your session has set its own.
`colors: false` turns all of this off.

To give every recording the same look, put the `Set` lines in an option,
in the document’s setup chunk. A tape’s own settings win over these.

``` r

options(conch.vhs.settings = c('Set Theme "Dracula"', "Set FontSize 30"))
```

## Captions and cross-references

A recording is a figure. `fig-cap`, `fig-alt`, `fig-align` and
`out-width` work as they do for a plot, and in Quarto a chunk with a
label that starts with `fig-` gets a number, to refer to in the text:

```` markdown
```{vhs}
#| label: fig-demo
#| fig-cap: "The demo, in a terminal."
#| out-width: 80%
Type "make"
Enter
Sleep 2s
```

@fig-demo shows how it goes.
````

## Mistakes in a tape

VHS checks a tape before it runs. An error stops the render, and gives
the line within the chunk; with `error: true`, it shows in the document
instead:

``` vhs
Set FontSize 30
Enter
Slep 2s
#> Error: vhs can't read the tape:
#>   3 │ Slep 2s
#>       ^^^^ Invalid command: Slep
#> 
#>   3 │ Slep 2s
#>            ^ Invalid command: 2
#> 
#>   3 │ Slep 2s
#>             ^ Invalid command: s
```

A command that fails in the terminal is no mistake as far as VHS knows,
so look at a recording before you show it.

## Caching

A tape plays in real time, so a minute of video takes a minute to
record, at every render. `cache: true` keeps the recording until the
tape or the chunk’s options change:

```` markdown
```{vhs}
#| label: demo
#| cache: true
Type "make"
Enter
Sleep 2s
```
````

knitr can’t see everything that a recording depends on: a new version of
the program it runs, say, or what an earlier chunk set up in the
session. For the first, delete the cache, the folder that ends in
`_cache` next to the document. For the second, cache that earlier chunk
too, and name it in this one’s `dependson` option.

## What to know

- **Give slow commands time.** `Wait+Screen /pattern/` waits until the
  screen matches, 15 seconds at most unless you say, as in
  `Wait+Screen@60s /pattern/`. The chunk option `timeout` limits the
  whole recording, in seconds.
- **VHS ignores a setting after the first command**, but for
  `TypingSpeed`, so the `Set` lines go first. conch warns about a late
  one.
- **Aliases and functions** are there, but not the shell’s startup
  files, such as `~/.zshrc`: VHS leaves those out, as conch’s sessions
  do. An R in a recording doesn’t read your `.Rprofile` either.
- **On Windows**, `vhs` chunks haven’t been tested.
- **conch never publishes a recording**, even if you have set VHS’s own
  `VHS_PUBLISH`.
