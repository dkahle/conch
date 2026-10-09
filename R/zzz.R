the <- new.env(parent = emptyenv())

.onLoad <- function(libname, pkgname) {
  # knitr's own zsh engine starts a new shell for every chunk; take its place
  the$builtin_engine <- knitr::knit_engines$get("zsh")
  knitr::knit_engines$set(zsh = eng_zsh)
  knitr::cache_engines$set(zsh = cache_zsh)
}

.onUnload <- function(libpath) {
  zsh_restart(NULL)
  knitr::knit_engines$set(zsh = the$builtin_engine)
  knitr::cache_engines$set(zsh = NULL)
}
