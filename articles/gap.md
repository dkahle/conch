# GAP

knitr has no GAP engine of its own. With conch loaded, every `gap` chunk
in a document runs in one long-lived GAP process: the groups, functions
and variables one chunk makes are there for the chunks after it, and so
are the packages it loaded. GAP reads the code as if you typed it at its
prompt, and each statement’s value follows its code, just as GAP prints
it.

## Setting up

[GAP](https://www.gap-system.org) is free. conch needs version 4.12
(2022) or later. On a Mac, install it with Homebrew, from GAP’s own
collection of recipes (`brew install gap-system/gap/gap`). On Debian or
Ubuntu, use `sudo apt install gap` (Ubuntu 22.04’s is too old), and with
conda, on either, `conda install -c conda-forge gap`. GAP’s site also
has the source, to build yourself. conch can’t run GAP on Windows yet.
Then load conch in an R chunk at the top of the document, which
`include: false` can hide:

``` r

library(conch)
```

From there on, every `gap` chunk runs in one shared GAP. This vignette
is built that way.

## One GAP for the whole document

``` gap
g := SymmetricGroup(4);
#> Sym( [ 1 .. 4 ] )

Size(g);
#> 24
DerivedSubgroup(g);
#> Alt( [ 1 .. 4 ] )
```

The next chunk still has the group `g`. A statement can span lines, and
as at GAP’s prompt, one that ends with `;;` doesn’t show its value:

``` gap
orders := function(h)
  # how many elements there are of each order
  return Collected(List(h, Order));
end;;

orders(g);
#> [ [ 1, 1 ], [ 2, 9 ], [ 3, 8 ], [ 4, 6 ] ]
```

`last`, `last2` and `last3` are the values before, and `time` is how
long the last statement took, in milliseconds:

``` gap
2^61 - 1;
#> 2305843009213693951

IsPrime(last);
#> true
```

## More examples

A character table:

``` gap
Display(CharacterTable(g));
#> CT1
#> 
#>      2  3  2  3  .  2
#>      3  1  .  .  1  .
#> 
#>        1a 2a 2b 3a 4a
#>     2P 1a 1a 1a 3a 2b
#>     3P 1a 2a 2b 1a 4a
#> 
#> X.1     1 -1  1  1 -1
#> X.2     3 -1 -1  .  1
#> X.3     2  .  2 -1  .
#> X.4     3  1 -1  . -1
#> X.5     1  1  1  1  1
```

A group from generators and relations, and what it is:

``` gap
f := FreeGroup("a", "b");;
a := f.1;; b := f.2;;
q := f / [a^4, b^2 * a^-2, b^-1 * a * b * a];
#> <fp group on the generators [ a, b ]>

Size(q);
#> 8
StructureDescription(q);
#> "Q8"
```

GAP’s packages work as usual. `LoadPackage("smallgrp");;` loads one that
lists the groups of small orders (GAP loads this one by itself, too):

``` gap
NumberSmallGroups(16);
#> 14

List(AllSmallGroups(8), StructureDescription);
#> [ "C8", "C4 x C2", "D8", "Q8", "C2 x C2 x C2" ]
```

And the group of a Rubik’s cube, from the turns of its six faces. The
only move, other than none, that commutes with all others flips every
edge where it is:

``` gap
cube := Group(
  ( 1, 3, 8, 6)( 2, 5, 7, 4)( 9,33,25,17)(10,34,26,18)(11,35,27,19),
  ( 9,11,16,14)(10,13,15,12)( 1,17,41,40)( 4,20,44,37)( 6,22,46,35),
  (17,19,24,22)(18,21,23,20)( 6,25,43,16)( 7,28,42,13)( 8,30,41,11),
  (25,27,32,30)(26,29,31,28)( 3,38,43,19)( 5,36,45,21)( 8,33,48,24),
  (33,35,40,38)(34,37,39,36)( 3, 9,46,32)( 2,12,47,29)( 1,14,48,27),
  (41,43,48,46)(42,45,47,44)(14,22,30,38)(15,23,31,39)(16,24,32,40)
);;

Size(cube);
#> 43252003274489856000
Center(cube);
#> Group([ (2,34)(4,10)(5,26)(7,18)(12,37)(13,20)(15,44)(21,28)(23,42)(29,36)
#>   (31,45)(39,47) ])
```

## How results print

GAP breaks its lines to fit the screen. In a chunk, they’re as wide as
R’s, so `options(width = )` in an R chunk changes that. GAP’s own
`SizeScreen()` does too, from then on:

``` gap
SizeScreen([40]);;
List([1 .. 20], n -> n^2);
#> [ 1, 4, 9, 16, 25, 36, 49, 64, 81, 
#>   100, 121, 144, 169, 196, 225, 256, 
#>   289, 324, 361, 400 ]
```

GAP puts a `\` at the end of a line where it breaks a long number,
string or word. To have a long line in one piece, turn that off with
`SetPrintFormattingStatus("*stdout*", false);`.

Where an R chunk would mark output with `#>`, a `gap` chunk does the
same, as `#` starts a comment in GAP too. With `comment: ""` (Quarto’s
default), output appears as it is.

## Errors

An error stops the chunk, and the render unless the chunk has
`error: true`. Then the error follows the statement that failed, and the
code after it shows without output. There’s no `brk>` prompt as when you
work in GAP, just the message and GAP’s list of the calls that led to
it. In that, `*stdin*:<line>` counts lines from the top of the chunk
that has the code.

``` gap
average := function(l)
  return Sum(l) / Length(l);
end;;

average([1, 2, 6]);
#> 3

average([]);
#> Error, Rational operations: <divisor> must not be zero
#> Stack trace:
#> *[1] Sum( l ) / Length( l )
#>    @ *stdin*:2
#> <function "average">( <arguments> )
#>  called from read-eval loop at *stdin*:7

average([1, 2]);
```

conch has GAP check a chunk’s syntax before it runs any of it, so with a
syntax error, or a missing `;`, none of the chunk runs:

``` gap
Print("This doesn't print.\n");

if IsPrime(91) then
  Print("prime\n")
fi;
#> Syntax error: ; expected in *stdin*:5
#> fi;
#> ^^
```

## From R

[`gap_run()`](https://www.kahle.io/conch/reference/gap_run.md) runs code
in a session from R. It prints the output, or with `intern = TRUE`
returns the lines.

``` r

gap_run("IsNormal(g, DerivedSubgroup(g));")
#> true

gap_run("Order(Random(g)) in [1, 2, 3, 4];", intern = TRUE)
#> [1] "true"
```

[`gap_restart()`](https://www.kahle.io/conch/reference/zsh_restart.md)
kills a session; the next chunk or call that uses it starts a fresh GAP.

## Finding GAP

conch starts the GAP that `options(conch.gap = )` names (the program, or
the folder it was built or installed in). Otherwise it looks for `gap`
on the `PATH`, then where Homebrew, Linux and conda put it, and for a
folder such as `gap-4.16.1` in your home directory, `/opt` or
`/usr/local`. A chunk’s `engine.path` does the same for the chunk that
starts a session.

## Chunk options

Along with knitr’s usual ones (`eval`, `echo`, `include`, `collapse`,
`results`, …), `gap` chunks take:

- `session`: the session to run in. Each name is its own GAP; the
  default is `"default"`.
- `timeout`: seconds to wait before killing a computation that takes too
  long. The default is `getOption("conch.timeout", Inf)`.
- `error`: whether an error lets the render go on.
- `engine.path`: the GAP to start, as above.

## How it works

Each session is a GAP process that conch starts and holds open, running
a short GAP program of conch’s. For each chunk, conch writes the code to
a temporary file and sends that program its name. It splits the code
into statements, has GAP check their syntax, and then has GAP read them
one at a time, with a mark after each so that conch can tell which
printed what.

## Things to know

- **GAP starts without your own settings** (`-r`), so your `gaprc` and
  `gap.ini` aren’t read, and a document renders the same on any machine.
  Packages in your own GAP folder are still there for `LoadPackage()`.
- **A chunk can’t ask for input.** Code and programs that read it get
  its end at once, and what needs the whole terminal, such as
  `Browse()`, doesn’t work. `?SymmetricGroup` prints that page of the
  manual, if the manuals are installed.
- **What a program prints comes in order**, except that GAP holds back
  the start of a line that isn’t finished: in a loop, `Print()` a `"\n"`
  before you [`Exec()`](https://rdrr.io/r/base/Tailcall.html).
- **Random choices repeat**, since GAP starts from the same seed each
  time.
- **`quit;` and `QUIT;` end the session**; conch says so, and the next
  chunk gets a fresh GAP.
- **Sessions last as long as the R process**, as R’s own variables do.
  `quarto render` and the RStudio buttons start a new R process each
  time, so every render starts fresh. If you render repeatedly from one
  R console, call `gap_restart(NULL)` between renders.
- **Caching saves no time.** A cached chunk shows its saved output, but
  conch runs its code again, discarding the output, so later chunks
  still see its effects. Quarto’s `freeze` works as usual.
- **Don’t cache the setup chunk.** If you turn caching on for every
  chunk, give the [`library(conch)`](https://www.kahle.io/conch/) chunk
  `cache: false`. knitr skips a cached R chunk that hasn’t changed, so
  otherwise conch may not load in a later render, and `gap` chunks don’t
  run.
