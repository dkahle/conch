the <- new.env(parent = emptyenv())
the$line_maps <- new.env(parent = emptyenv())

.onLoad <- function(libname, pkgname) {
  # knitr's own zsh and bash engines start a new shell for every chunk; take
  # their place
  the$builtin_engines <- knitr::knit_engines$get(c("zsh", "bash"))
  knitr::knit_engines$set(zsh = eng_zsh, bash = eng_bash)
  knitr::cache_engines$set(zsh = cache_zsh, bash = cache_bash)
}

.onUnload <- function(libpath) {
  zsh_restart(NULL)
  bash_restart(NULL)
  knitr::knit_engines$set(the$builtin_engines)
  knitr::cache_engines$set(zsh = NULL, bash = NULL)
}
