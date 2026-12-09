# Color Mathematica code

Pandoc, which colors the code in R Markdown and Quarto documents, has a
grammar for Mathematica, but it matches names without regard to case, so
most of your own symbols, such as `f` and `x`, show as built-in
functions, and it doesn't know `wolfram` code blocks. conch comes with
one, in the KDE format pandoc reads, and this gives its path. It colors
as a notebook does once the code has run: pattern names (`x_`, `opts:`)
and slots (`#`, `#1`) stand out, and so do comments, which is how conch
writes output, and strings. Symbols, built-in or not, numbers and
operators stay plain. It colors `mathematica`, `wolfram`, `wl` and `wls`
code blocks, in HTML and PDF.

## Usage

``` r
mathematica_syntax()
```

## Value

The path of the grammar, a file named `mathematica.xml`.

## Details

Unlike a notebook, it can't color a pattern's uses on the right of `:=`,
or the local variables of `Module` and the like.

In R Markdown, pass it to pandoc in the output format's options:

    output:
      html_document:
        pandoc_args: !expr c("--syntax-definition", conch::mathematica_syntax())

Quarto's options can't run R, so copy the file next to the document
once, with `file.copy(conch::mathematica_syntax(), ".")`, and name it
there:

    syntax-definitions:
      - mathematica.xml

## Examples

``` r
mathematica_syntax()
#> [1] "/home/runner/work/_temp/Library/conch/syntax/mathematica.xml"
```
