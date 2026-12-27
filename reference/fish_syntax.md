# Color fish code

Pandoc, which colors the code in R Markdown and Quarto documents, has no
grammar for fish. conch comes with one, in the KDE format pandoc reads,
and this gives its path. It colors `fish` code blocks, in HTML and PDF.

## Usage

``` r
fish_syntax()
```

## Value

The path of the grammar, a file named `fish.xml`.

## Details

In R Markdown, pass it to pandoc in the output format's options:

    output:
      html_document:
        pandoc_args: !expr c("--syntax-definition", conch::fish_syntax())

Quarto's options can't run R, so copy the file next to the document
once, with `file.copy(conch::fish_syntax(), ".")`, and name it there:

    syntax-definitions:
      - fish.xml

## Examples

``` r
fish_syntax()
#> [1] "/home/runner/work/_temp/Library/conch/syntax/fish.xml"
```
