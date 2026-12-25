# The startup file of the R that a vhs chunk records: make it a copy of the
# document's R, from what r_state() (in vhs-r.R) wrote down, and clear the
# screen. What couldn't be copied goes in a file for conch to warn about.
local({
  # the default packages, which R would attach only after this
  .First.sys()
  file <- Sys.getenv("CONCH_STATE")
  width <- suppressWarnings(as.integer(Sys.getenv("CONCH_WIDTH")))
  color <- Sys.getenv("CONCH_PROMPT")
  Sys.unsetenv(c("CONCH_STATE", "CONCH_WIDTH", "CONCH_PROMPT", "R_PROFILE_USER"))
  problems <- character()
  try_to <- function(what, expr) {
    tryCatch(suppressWarnings(suppressPackageStartupMessages(expr)), error = function(e) {
      problems <<- c(problems, paste0("couldn't ", what, ": ", conditionMessage(e)))
    })
  }

  con <- file(file, "rb")
  setup <- unserialize(con)
  if (!is.na(setup$profile)) Sys.setenv(R_PROFILE_USER = setup$profile)
  .libPaths(setup$libs)
  setwd(setup$dir)
  options(setup$options)
  # R takes a terminal to have 80 columns
  if (!is.na(width) && width >= 10) options(width = width)
  # (a plot would open a window on the screen of whoever renders the document)
  options(setWidthOnResize = TRUE, device = function(...) grDevices::pdf(NULL))
  # Prompts like those of VHS's shells. (\001 and \002 tell readline that
  # what's between them takes no room. libedit, which an R can have in its
  # place, loses the colors at best.)
  if (nzchar(color) && capabilities("cledit") && !grepl("EditLine", extSoftVersion()[["readline"]])) {
    paint <- function(x) paste0("\001", color, "\002", x, "\001\033[0m\002")
    options(prompt = paint("> "), continue = paint("+ "))
  }
  for (i in seq_along(setup$packages)) {
    pkg <- setup$packages[i]
    try_to(paste("attach the package", pkg), library(
      pkg, character.only = TRUE, lib.loc = c(setup$where[i], .libPaths()),
      warn.conflicts = FALSE, quietly = TRUE
    ))
  }
  for (pkg in setup$loaded) try(suppressWarnings(suppressMessages(loadNamespace(pkg))), silent = TRUE)

  global <- globalenv()
  try_to("copy the document's objects", {
    saved <- unserialize(con)
    objects <- saved$objects
    if (is.null(objects)) {
      # The document's code ran in an environment of its own. Here it's the
      # global one, so that its functions see what the tape changes.
      objects <- mget(saved$names, envir = saved$envir)
      objects <- lapply(objects, function(x) {
        if (is.function(x) && identical(environment(x), saved$envir)) environment(x) <- global
        x
      })
    }
    list2env(objects, global)
    if (any(grepl("^[.]__[CT]__", names(objects)))) methods::cacheMetaData(global, TRUE)
  })
  close(con)
  if (!is.null(setup$seed)) assign(".Random.seed", setup$seed, global)
  if (length(problems)) writeLines(problems, file.path(dirname(file), "problems"))
  cat("\033[H\033[2J\033[3J")
})
