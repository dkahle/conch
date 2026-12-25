# Starting Python where the document's is, for a vhs chunk with
# `shell: python`. The document's Python is the one that knitr's python chunks
# run in: reticulate's, in this R process.

# bash turns into a Python that reads inst/python/start.py as its startup file.
python_start <- function(dir, colors = TRUE) {
  state <- file.path(dir, "state")
  python <- live_python()
  if (is.null(python)) python <- default_python() else python_state(state)
  start <- system.file("python", "start.py", package = "conch")
  bash_start(dir = dir, colors = colors, c(
    paste0("\\export CONCH_STATE=", sh_quote(forward_slashes(state))),
    "\\export CONCH_STARTUP=\"${PYTHONSTARTUP-}\"",
    paste0("\\export PYTHONSTARTUP=", sh_quote(start)),
    # keep the recording and the user's own history apart
    paste0("\\export PYTHON_HISTORY=", sh_quote(forward_slashes(file.path(dir, "history")))),
    # (a plot would open a window on the screen of whoever renders the document)
    "\\export MPLBACKEND=agg",
    paste("\\exec", python_command(python))
  ))
}

python_command <- function(python) paste(sh_quote(forward_slashes(python)), "-q")

# The Python program that reticulate runs; NULL if it hasn't started one. (conch
# doesn't need reticulate, and this mustn't be what starts its Python.)
live_python <- function() {
  if (!isNamespaceLoaded("reticulate") || !from_reticulate("py_available")(FALSE)) return()
  from_reticulate("py_config")()$python
}

from_reticulate <- function(name) getExportedValue("reticulate", name)

# The one that python chunks would run, as far as that's easy to tell.
default_python <- function() {
  chosen <- Sys.getenv("RETICULATE_PYTHON")
  if (chosen == "managed") chosen <- ""
  path <- knitr::opts_chunk$get("engine.path")
  if (is.list(path) && nzchar(path[["python"]] %||% "")) chosen <- path[["python"]]
  if (nzchar(chosen)) {
    found <- unname(Sys.which(path.expand(chosen)))
    if (!nzchar(found)) stop("can't find Python at ", chosen, call. = FALSE)
    return(found)
  }
  found <- unname(Sys.which(c("python3", if (is_windows()) "python")))
  found <- found[nzchar(found)]
  if (!length(found)) stop("can't find python3", call. = FALSE)
  found[1]
}

# Write down what the document's Python has set up, for start.py. It runs
# inst/python/state.py there, as a module that's gone afterwards.
python_state <- function(file) {
  quote <- function(x) paste0("\"", gsub("([\"\\\\])", "\\\\\\1", enc2utf8(x)), "\"")
  script <- system.file("python", "state.py", package = "conch")
  # (reticulate has its own folder on the path)
  skip <- system.file("python", package = "reticulate")
  from_reticulate("py_run_string")(local = TRUE, paste(c(
    "import sys, types",
    "m = types.ModuleType('_conch_state')",
    "sys.modules['_conch_state'] = m",
    "try:",
    sprintf("  with open(%s, encoding='utf-8') as f: exec(compile(f.read(), f.name, 'exec'), m.__dict__)", quote(script)),
    sprintf("  m.save(%s, [%s])", quote(file), quote(skip)),
    "finally:",
    "  del sys.modules['_conch_state']"
  ), collapse = "\n"))
  invisible(file)
}
