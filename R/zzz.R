the <- new.env(parent = emptyenv())
the$line_maps <- new.env(parent = emptyenv())
the$groups <- list()
the$wsl_dirs <- list()
the$m2_programs <- list()
the$matlab_programs <- list()
the$m2_logs <- list()
the$remotes <- list()
the$in_run_chunk <- FALSE

.onLoad <- function(libname, pkgname) {
  # knitr's own zsh, bash, octave, node and ruby engines start a new process for
  # every chunk; take their place
  the$builtin_engines <- knitr::knit_engines$get(c("zsh", "bash", "octave", "node", "ruby"))
  # (knitr has no fish, mathematica, wolfram, macaulay2, m2, matlab, lean, lean4,
  # singular, gap, sage or vhs engine of its own)
  knitr::knit_engines$set(
    zsh = eng_zsh, bash = eng_bash, fish = eng_fish, mathematica = eng_mathematica, wolfram = eng_wolfram,
    macaulay2 = eng_macaulay2, m2 = eng_m2, matlab = eng_matlab, octave = eng_octave,
    lean = eng_lean, lean4 = eng_lean4, singular = eng_singular, node = eng_node,
    ruby = eng_ruby, gap = eng_gap, sage = eng_sage, vhs = eng_vhs
  )
  knitr::cache_engines$set(
    zsh = cache_zsh, bash = cache_bash, fish = cache_fish, mathematica = cache_mathematica, wolfram = cache_mathematica,
    macaulay2 = cache_macaulay2, m2 = cache_macaulay2, matlab = cache_matlab,
    octave = cache_octave, lean = cache_lean, lean4 = cache_lean, singular = cache_singular,
    node = cache_node, ruby = cache_ruby, gap = cache_gap, sage = cache_sage, vhs = cache_vhs
  )
  # As R exits, processx kills the sessions' processes, and on Unix whatever
  # they started. On Windows, conch has to see to that.
  if (is_windows()) reg.finalizer(the, function(e) {
    zsh_restart(NULL)
    bash_restart(NULL)
  }, onexit = TRUE)
}

.onUnload <- function(libpath) {
  zsh_restart(NULL)
  bash_restart(NULL)
  fish_restart(NULL)
  mathematica_restart(NULL)
  macaulay2_restart(NULL)
  matlab_restart(NULL)
  octave_restart(NULL)
  lean_restart(NULL)
  singular_restart(NULL)
  node_restart(NULL)
  ruby_restart(NULL)
  gap_restart(NULL)
  sage_restart(NULL)
  knitr::knit_engines$set(the$builtin_engines)
  knitr::knit_engines$set(
    fish = NULL, mathematica = NULL, wolfram = NULL, macaulay2 = NULL, m2 = NULL, matlab = NULL, lean = NULL,
    lean4 = NULL, singular = NULL, gap = NULL, sage = NULL, vhs = NULL
  )
  knitr::cache_engines$set(
    zsh = NULL, bash = NULL, fish = NULL, mathematica = NULL, wolfram = NULL, macaulay2 = NULL, m2 = NULL,
    matlab = NULL, octave = NULL, lean = NULL, lean4 = NULL, singular = NULL, node = NULL,
    ruby = NULL, gap = NULL, sage = NULL, vhs = NULL
  )
}
