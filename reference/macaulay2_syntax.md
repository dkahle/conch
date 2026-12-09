# Color Macaulay2 code

Pandoc, which colors the code in R Markdown and Quarto documents, has no
grammar for Macaulay2. conch comes with one, in the KDE format pandoc
reads, and this gives its path. It colors `macaulay2` and `m2` code
blocks, in HTML and PDF, with M2's own lists of its keywords, types,
functions and constants, and the output conch puts in them reads as
comments.

## Usage

``` r
macaulay2_syntax()
```

## Value

The path of the grammar, a file named `macaulay2.xml`.

## Details

In R Markdown, pass it to pandoc in the output format's options:

    output:
      html_document:
        pandoc_args: !expr c("--syntax-definition", conch::macaulay2_syntax())

Quarto's options can't run R, so copy the file next to the document
once, with `file.copy(conch::macaulay2_syntax(), ".")`, and name it
there:

    syntax-definitions:
      - macaulay2.xml

## Examples

``` r
macaulay2_syntax()
#> [1] "/home/runner/work/_temp/Library/conch/syntax/macaulay2.xml"
```
