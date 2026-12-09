# Set shell variables from R

Length-one vectors become scalars, longer (or empty) vectors become
arrays, and named vectors become associative arrays (which bash has from
version 4). Values are converted to text, and numbers are written out in
full, never in scientific notation.

## Usage

``` r
zsh_set(..., .session = "default")

bash_set(..., .session = "default")
```

## Arguments

- ...:

  Named values, e.g. `zsh_set(n = 3, files = c("a.csv", "b.csv"))`.

- .session:

  Session name.

## Value

`NULL`, invisibly.

## Examples

``` r
zsh_set(n = 3, fruits = c("apple", "fig"))
zsh_run('for i in {1..$n}; do print -r -- "$i: $fruits"; done')
#> 1: apple fig
#> 2: apple fig
#> 3: apple fig
zsh_restart()
bash_set(n = 3, fruits = c("apple", "fig"))
bash_run('for ((i = 1; i <= n; i++)); do echo "$i: ${fruits[*]}"; done')
#> 1: apple fig
#> 2: apple fig
#> 3: apple fig
bash_restart()
```
