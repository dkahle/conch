# Restart shell sessions

Kills the shell process (or Wolfram kernel, M2 process, MATLAB or Lean)
behind a session. The next chunk or call that uses the session starts a
fresh one.

## Usage

``` r
zsh_restart(session = "default")

bash_restart(session = "default")

mathematica_restart(session = "default")

macaulay2_restart(session = "default")

matlab_restart(session = "default")

lean_restart(session = "default")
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
call `zsh_restart(NULL)`, `bash_restart(NULL)`,
`mathematica_restart(NULL)`, `macaulay2_restart(NULL)`,
`matlab_restart(NULL)` and `lean_restart(NULL)` between renders to get
the same.
