# Color Lean code

Pandoc, which colors the code in R Markdown and Quarto documents, has no
grammar for Lean. conch comes with one, in the KDE format pandoc reads,
and this gives its path. It colors `lean` and `lean4` code blocks, in
HTML and PDF, and the output conch puts in them reads as comments.

## Usage

``` r
lean_syntax()
```

## Value

The path of the grammar, a file named `lean.xml`.

## Details

In R Markdown, pass it to pandoc in the output format's options:

    output:
      html_document:
        pandoc_args: !expr c("--syntax-definition", conch::lean_syntax())

Quarto's options can't run R, so copy the file next to the document
once, with `file.copy(conch::lean_syntax(), ".")`, and name it there:

    syntax-definitions:
      - lean.xml

## Examples

``` r
lean_syntax()
#> [1] "/home/runner/work/_temp/Library/conch/syntax/lean.xml"
```
