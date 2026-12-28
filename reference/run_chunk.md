# Run the chunk at the cursor, in Positron or RStudio

Runs the chunk of a `.qmd` or `.Rmd` document that the cursor is in, in
its session in this R process, and shows its output in the console.
Later chunks and calls such as
[`zsh_run()`](https://www.kahle.io/conch/reference/zsh_run.md) see its
effects. Figures show in the Plots pane, and recordings in the Viewer.
The document needn't be saved.

## Usage

``` r
run_chunk()
```

## Value

`NULL`, invisibly. A chunk that fails is an error, unless its option
`error` is `TRUE`.

## Details

R chunks run too, in the global environment, so one key does for the
whole document. conch doesn't run Python and Julia chunks; the editor
itself does.

It's made for Positron, whose own "Run Cell" doesn't know most of
conch's languages, and sends `bash` chunks to a terminal. RStudio's Run
button runs conch's chunks by itself, with the output below the chunk.

To put it on a key in Positron, choose "Preferences: Open Keyboard
Shortcuts (JSON)" from the Command Palette, and add this to the list,
with a key that you like:

    {
      "key": "cmd+alt+enter",
      "command": "workbench.action.executeCode.console",
      "when": "editorTextFocus && editorLangId == quarto",
      "args": { "langId": "r", "code": "conch::run_chunk()" }
    }

It's also an addin, "Run conch chunk": in Positron, choose "R: Run
RStudio Addin" from the Command Palette, and in RStudio, use the Addins
menu, where a key can be set too.

A chunk runs in the document's folder, or in knitr's `root.dir`, as in a
render: a session that it starts begins there, and an R chunk goes back
to the console's folder when it's done. Options that a setup chunk sets,
with `knitr::opts_chunk$set()`, count if you've run that chunk. A chunk
that takes its code from other chunks (`ref.label`, `<<name>>`) doesn't
get it here. An interrupted chunk's session ends.

It needs the rstudioapi package, which works in both editors. The cursor
has to be in the text of the document, not in the visual editor.

## Examples

``` r
if (FALSE) { # \dontrun{
run_chunk()
} # }
```
