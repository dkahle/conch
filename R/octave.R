# GNU Octave sessions. Octave runs MATLAB's language, so these share what
# matlab.R does with a run's output and figures. But Octave has a parser of its
# own, code that MATLAB doesn't take, and another way of starting, so what runs
# in the session is in inst/octave.

#' Run code in a persistent Octave session
#'
#' Sends GNU Octave code to a long-lived Octave process, so the variables and
#' functions it defines are still there for the next call. This is what
#' `octave` chunks use. Each top-level statement runs in turn, in the base
#' workspace, as if it were typed at Octave's prompt, and its output prints as
#' Octave shows it there, without the blank lines at the start and end. A
#' trailing `;` hides a value. An error stops the code there, and `return` ends
#' it. A function can be defined anywhere in the code; code before it can call
#' it, as in MATLAB, and so can later calls.
#'
#' Octave is found from `options(conch.octave = )` (the `octave` program, or
#' the folder it's installed in), then `octave` or `octave-cli` on the `PATH`,
#' then the usual install locations. It starts without your `.octaverc`, so a
#' document renders the same on any machine.
#'
#' Code can't ask for anything while it runs: `input()`, `keyboard`, and
#' `pause` with no argument are errors.
#'
#' @param code Octave code, as a string or a character vector of lines.
#' @inheritParams zsh_run
#' @return The exit status: 0, 1 if the code stopped at an error, or 2 if it
#'   has a syntax error, which Octave finds before running any of it. With
#'   `intern = TRUE`, the output lines, with a `"status"` attribute when the
#'   status isn't 0.
#' @export
#' @examples
#' \dontrun{
#' octave_run("A = magic(4)")
#' octave_run("A(2, :)")
#' octave_run(c("sq(3)", "function y = sq(x)", "  y = x.^2;", "end"))
#' octave_restart()
#' }
octave_run <- function(code, session = "default", intern = FALSE,
                       timeout = getOption("conch.timeout", Inf)) {
  finish_run(run_matlab(as_lines(code), session, timeout, shell = "octave"), intern)
}

#' @rdname zsh_restart
#' @order 5
#' @export
octave_restart <- function(session = "default") restart("octave", session)

#' The knitr engine for Octave chunks
#'
#' Loading conch makes this knitr's `octave` engine, in place of the built-in
#' one, which starts a new Octave for every chunk. Every `octave` chunk then
#' runs in one long-lived GNU Octave process (see [octave_run()]), and each
#' statement's output appears right after its code, as Octave shows it at its
#' prompt.
#'
#' These chunks work as `matlab` chunks do (see [eng_matlab()]), for people
#' without MATLAB, and take the same options: `session`, `timeout`, `error` and
#' `engine.path` (see [eng_zsh()]), and `fig.width`, `fig.height`, `dpi`, `dev`
#' and the rest for figures. Every figure open when the chunk ends becomes one
#' of the document's, after the last statement that ran while it was the
#' current figure. Chunk options go on lines that start with `#|`.
#'
#' Octave draws without opening windows, but it needs one of two things: a
#' display (a screen that you're logged in at, or a virtual one, such as
#' `xvfb-run` makes on Linux), or gnuplot.
#'
#' An error stops the chunk, and the render unless `error` is `TRUE`. Then
#' the error shows after the statement that failed, and the code after it
#' shows without output. Octave checks a chunk's syntax before running any
#' of it, so a syntax error means nothing runs. Line numbers in errors and
#' warnings count from the top of the chunk that the code is in.
#'
#' @inheritParams eng_zsh
#' @return The chunk's output, for knitr.
#' @export
eng_octave <- function(options) eng_shell(options, "octave")

cache_octave <- function(options) cache_shell(options, "octave")

# Where to find Octave when neither engine.path nor options(conch.octave) says.
# (An R started from the Dock or the Finder doesn't have Homebrew's bin on its
# PATH.) `octave` can draw with Qt, which octave-cli can't.
octave_path <- function() {
  candidates <- c(
    unname(Sys.which(c("octave", "octave-cli"))),
    "/opt/homebrew/bin/octave", "/usr/local/bin/octave", "/usr/bin/octave",
    if (is_windows()) windows_octaves()
  )
  found <- Filter(nzchar, vapply(candidates, octave_in, "", USE.NAMES = FALSE))
  if (!length(found)) {
    stop(
      "can't find GNU Octave; set `options(conch.octave = )` to the path of octave",
      call. = FALSE
    )
  }
  found[1]
}

# The Octave a path names: the path itself, or the program in an install
# folder. "" if there's none.
octave_in <- function(path) {
  path <- path.expand(path)
  if (!nzchar(path) || !file.exists(path)) return("")
  if (!dir.exists(path)) return(path)
  inside <- file.path(path, c("bin/octave", "bin/octave-cli", "mingw64/bin/octave-cli.exe"))
  inside <- inside[file.exists(inside) & !dir.exists(inside)]
  if (length(inside)) inside[1] else ""
}

# The Windows installer's folders, such as C:/Program Files/GNU Octave/Octave-9.2.0,
# newest first.
windows_octaves <- function(root = file.path(Sys.getenv("ProgramFiles"), "GNU Octave")) {
  dirs <- list.files(root, pattern = "^Octave-[0-9.]+$", full.names = TRUE)
  dirs[order(numeric_version(sub("^Octave-", "", basename(dirs))), decreasing = TRUE)]
}

# Octave gets paths in environment variables, as MATLAB does.
octave_env <- function() {
  # the session's own folder, for the classes that chunks define
  dir <- tempfile("conch-octave")
  dir.create(dir)
  c(
    "current",
    CONCH_OCTAVE = system.file("octave", package = "conch"),
    CONCH_FUNCTIONS = dir
  )
}

# A warning in a function comes with the calls that led to it, down to
# conch_run's own; drop those, and the list if that leaves nothing in it. Also
# drop what macOS's OpenGL logs on stderr when a session first draws, which can
# come after output that doesn't end its line.
octave_tidy <- function(x) {
  x <- gsub("FALLBACK \\(log once\\): [^\n]*(\n|\\z)", "", x, perl = TRUE)
  x <- gsub("(?m)^    conch_run\\b[^\n]*\n", "", x, perl = TRUE)
  gsub("(?m)^warning: called from\n(\n|\\z)", "", x, perl = TRUE)
}

octave_failure <- function(res) {
  switch(res$state,
    timeout = sprintf(paste(
      "octave didn't finish within %s seconds, so conch killed the session;",
      "its variables and other state are gone"
    ), format(res$timeout)),
    died = sprintf(paste(
      "the octave session ended with exit status %d (`exit`, `quit` or a crash),",
      "so its variables and other state are gone"
    ), res$status),
    switch(as.character(res$status),
      "1" = "octave stopped at an error",
      "2" = "octave found a syntax error, so none of the code ran",
      "4" = "conch couldn't run its Octave code; has the code changed Octave's path?",
      "5" = "conch's Octave code failed; this version of Octave may be too old or too new",
      sprintf("octave stopped with status %d", res$status)
    )
  )
}
