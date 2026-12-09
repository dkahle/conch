# Read a shell variable into R

Scalars come back as a string, integer variables as numbers (floats too,
in zsh), arrays as character vectors (integer arrays as numbers, in
bash), and associative arrays as named character vectors sorted by key.

## Usage

``` r
zsh_get(name, session = "default")

bash_get(name, session = "default")
```

## Arguments

- name:

  Variable name.

- session:

  Session name. Each name is a separate shell process, and zsh and bash
  sessions are separate even when they share a name.

## Value

The variable's value. It's an error if the variable isn't set.

## Examples

``` r
zsh_run("fruits=(apple fig); typeset -i n=3")
zsh_get("fruits")
#> [1] "apple" "fig"  
zsh_get("n")
#> [1] 3
zsh_restart()
bash_run("fruits=(apple fig); declare -i n=3")
bash_get("fruits")
#> [1] "apple" "fig"  
bash_get("n")
#> [1] 3
bash_restart()
```
