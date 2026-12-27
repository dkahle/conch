# conch's vignettes run all of its languages and VHS, which R CMD check and pkgdown can't count
# on having. So each vignette's source is <name>.Rmd.orig, and this script knits it, on a machine that has
# them, into the <name>.Rmd that they build, with its output and figures in
# place.
# Run it from the package's root after changing a vignette or conch, naming
# the vignettes to knit, or none for all of them:
#
#   Rscript vignettes/precompile.R
#   Rscript vignettes/precompile.R matlab mathematica
#
# It knits with the working copy of conch, not an installed one.

pkgload::load_all(quiet = TRUE)
# Figures at twice their pixels, shown at their size, as rmarkdown and Quarto
# make them (knit() alone makes them at 1x, which looks blurry on a high-DPI
# screen). knitr needs the png package to give such a figure its width.
if (!requireNamespace("png", quietly = TRUE)) {
  stop("knitting the vignettes needs the png package, to size their figures")
}
knitr::opts_chunk$set(fig.retina = 2)
# As rmarkdown tells knitr when it renders to HTML. (Otherwise a figure
# without fig.cap gets the caption "plot of chunk <label>".)
knitr::opts_knit$set(rmarkdown.pandoc.to = "html")
names <- commandArgs(trailingOnly = TRUE)
if (!length(names)) {
  names <- sub("[.]Rmd[.]orig$", "", list.files("vignettes", "[.]Rmd[.]orig$"))
}
setwd("vignettes")
for (name in names) {
  message("knitting ", name)
  # Each vignette starts with fresh sessions, as a render of its own would.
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
  unlink(Sys.glob(paste0(name, "-*.", c("png", "svg", "pdf", "jpeg", "mp4", "gif"))))
  knitr::knit(paste0(name, ".Rmd.orig"), paste0(name, ".Rmd"), envir = new.env(), quiet = TRUE)
}
