# Starting R where the document's is, for a vhs chunk with `shell: R`.

# bash turns into an R that reads inst/start.R as its startup file.
r_start <- function(dir, colors = TRUE) {
  state <- file.path(dir, "state")
  r_state(state)
  bin <- if (is_windows()) file.path(forward_slashes(R.home("bin")), "Rterm.exe") else file.path(R.home("bin"), "R")
  bash_start(dir = dir, colors = colors, c(
    # what tells R's packages that they're in a test, or an IDE's console
    "\\unset R_TESTS TESTTHAT RSTUDIO RSTUDIO_CONSOLE_COLOR POSITRON",
    paste0("\\export CONCH_STATE=", sh_quote(state)),
    paste0("\\export R_PROFILE_USER=", sh_quote(system.file("start.R", package = "conch"))),
    paste("\\exec", sh_quote(bin), "--quiet --no-save --no-restore --no-site-file --no-environ")
  ))
}

# The options worth copying: those that change results or how they print, not
# those that knitr sets for a document.
r_options <- c(
  "digits", "digits.secs", "scipen", "OutDec", "show.signif.stars", "contrasts", "na.action", "ts.eps"
)

# Write down what the document's R has set up, for inst/start.R: first what
# the objects may need, then the objects.
r_state <- function(file, envir = knitr::knit_global()) {
  packages <- rev(sub("^package:", "", grep("^package:", search(), value = TRUE)))
  # (conch is there for the document)
  packages <- setdiff(packages, c("base", "conch", getOption("defaultPackages")))
  # those that are only loaded, as by tibble::tibble(), can say how an object
  # prints (and these are there for the document too)
  loaded <- setdiff(loadedNamespaces(), c(packages, "conch", "knitr", "rmarkdown", "xfun", "evaluate"))
  names <- setdiff(ls(envir, all.names = TRUE), c(".Random.seed", ".Last.value"))
  con <- file(file, "wb")
  on.exit(close(con))
  put <- function(x) serialize(x, con, xdr = FALSE)
  put(list(
    dir = getwd(), libs = .libPaths(), packages = packages,
    where = vapply(packages, function(p) dirname(system.file(package = p)), "", USE.NAMES = FALSE),
    loaded = loaded, options = options()[intersect(r_options, names(options()))],
    seed = get0(".Random.seed", globalenv(), inherits = FALSE),
    profile = Sys.getenv("R_PROFILE_USER", NA)
  ))
  # (the global environment itself doesn't get written; another one does, with
  # all that's in it)
  put(if (identical(envir, globalenv())) {
    list(objects = mget(names, envir = envir))
  } else {
    list(names = names, envir = envir)
  })
  invisible(file)
}
