# Restart shell sessions

Kills the shell process (or the process of another language, such as the
Wolfram kernel or MATLAB) behind a session. The next chunk or call that
uses the session starts a fresh one.

## Usage

``` r
zsh_restart(session = "default")

bash_restart(session = "default")

fish_restart(session = "default")

mathematica_restart(session = "default")

macaulay2_restart(session = "default")

matlab_restart(session = "default")

octave_restart(session = "default")

lean_restart(session = "default")

singular_restart(session = "default")

node_restart(session = "default")

ruby_restart(session = "default")

gap_restart(session = "default")

sage_restart(session = "default")
```

## Arguments

- session:

  Session names. `NULL` restarts every session of that shell.

## Value

`NULL`, invisibly.

## Details

Sessions otherwise last as long as the R process. `quarto render` and
the RStudio Render and Knit buttons use a new R process each time, so
every render starts fresh. If you render repeatedly from one R console,
call `zsh_restart(NULL)`, `bash_restart(NULL)`, `fish_restart(NULL)`,
`mathematica_restart(NULL)`, `macaulay2_restart(NULL)`,
`matlab_restart(NULL)`, `octave_restart(NULL)`, `lean_restart(NULL)`,
`singular_restart(NULL)`, `node_restart(NULL)`, `ruby_restart(NULL)`,
`gap_restart(NULL)` and `sage_restart(NULL)` between renders to get the
same.

A session that
[`bash_connect()`](https://www.kahle.io/conch/reference/bash_connect.md)
or
[`zsh_connect()`](https://www.kahle.io/conch/reference/bash_connect.md)
put somewhere else starts over there.
