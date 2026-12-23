# Lean sessions. Lean isn't a shell either, so, as for MATLAB, these stand in
# for the shell pieces in shells.R, run.R and split.R: a session is `lean
# --run` on inst/lean/conch.lean (under `lake env` in a Lake project), which
# elaborates each run's commands with Lean's own frontend and prints conch's
# markers itself. Sessions, timeouts and read_result() are shared with the
# shells, but a session starts as MATLAB's does, waiting for a ready line;
# see start_lean().

#' Run code in a persistent Lean session
#'
#' Sends Lean 4 code to a long-lived Lean process, so the definitions,
#' theorems, notation, namespaces, sections, `open`s, `variable`s and
#' options it sets are still there for the next call. This is what `lean`
#' chunks use. The commands run one at a time, as in a .lean file, and every
#' command runs, whatever errors come before it. What `#eval`, `#check`,
#' `#print` and the like show in an editor's infoview prints as it is;
#' warnings and errors print as `lean` prints them,
#' `<stdin>:<line>:<column>: error: ...`, counting lines from the top of the
#' code.
#'
#' Imports go at the top of the session's first call (or chunk), which
#' loads them. A later `import` is an error: to change the imports, restart
#' the session with [lean_restart()].
#'
#' Lean is found from `options(conch.lean = )` (the `lean` program, or a
#' folder with `bin/lean` in it, such as `~/.elan`), then `lean` on the
#' `PATH`, then elan's own folder, `$ELAN_HOME/bin` or `~/.elan/bin`. conch
#' needs Lean 4.25 or later.
#'
#' In a Lake project, the session runs under `lake env`, so it has the
#' project's version of Lean (from its `lean-toolchain`) and its packages:
#' `import Mathlib` works in a project that requires Mathlib. The project is
#' the folder with a `lakefile.lean` or `lakefile.toml` in it, R's working
#' directory or the nearest one above it. `options(conch.lean.project = )`
#' names a project's folder instead, or with `FALSE`, ignores any project.
#' Either way, the code runs in R's working directory, so paths in it are
#' relative to that.
#'
#' With `goals = TRUE`, the output also shows the proof goals after each line
#' where a tactic ends, and after each line that ends with `by`, as an
#' editor's infoview shows them with the cursor at the end of that line (or
#' `no goals`).
#'
#' @param code Lean code, as a string or a character vector of lines.
#' @param goals Whether to show the proof goals. The default comes from
#'   `getOption("conch.lean.goals", FALSE)`.
#' @inheritParams zsh_run
#' @param timeout Seconds to wait for Lean to start, if the session needs
#'   starting, and then for the code to finish. If it takes longer, the
#'   session is killed and its state is lost. Importing Mathlib can take a
#'   while.
#' @return The exit status: 0, or 1 if Lean reported an error. With `intern
#'   = TRUE`, the output lines, with a `"status"` attribute when the status
#'   isn't 0.
#' @export
#' @examples
#' \dontrun{
#' lean_run("def sq (n : Nat) := n * n")
#' lean_run("#eval sq 12")
#' lean_run("theorem sq_two : sq 2 = 4 := rfl")
#' lean_restart()
#' }
lean_run <- function(code, session = "default", intern = FALSE,
                     timeout = getOption("conch.timeout", Inf), goals = NULL) {
  res <- run_lean(as_lines(code), session, timeout, opts = list(goals = lean_goals(goals)))
  finish_run(res, intern)
}

#' @rdname zsh_restart
#' @order 6
#' @export
lean_restart <- function(session = "default") restart("lean", session)

#' The knitr engine for Lean chunks
#'
#' Loading conch makes this knitr's `lean` engine, and `lean4` another name
#' for it; both share the same sessions. Every `lean` chunk then runs in one
#' long-lived Lean process (see [lean_run()]), and each command's output
#' appears right after its code: what `#eval`, `#check` and the like show,
#' and any warnings and errors. `trace_state` in a proof shows the goals at
#' that point.
#'
#' Besides the options shell chunks take (`session`, `timeout`, `error`,
#' `engine.path`, see [eng_zsh()]), these chunks understand `goals`: with
#' `goals: true`, a proof splits after each line where a tactic ends, and
#' after each line that ends with `by`, and the goals there show after it, as
#' an editor's infoview shows them with the cursor at the end of that line.
#' A message then shows after the line it's on. `options(conch.lean.goals =
#' TRUE)` makes that the default. Chunk options go on lines that start with
#' `#|`, as in other chunks.
#'
#' Output follows the chunk's `comment` option in Lean's terms: with a prefix
#' set (knitr's `##`, or `#>`), output lines start with `--` instead, so the
#' code and its output read as valid Lean. With `comment: ""` (Quarto's
#' default), output appears as it is.
#'
#' Every command runs, as in a .lean file, so an error doesn't stop the
#' chunk; but a chunk with an error stops the render unless `error` is
#' `TRUE`. Messages give positions as `<stdin>:<line>:<column>`, counting
#' lines from the top of the chunk.
#'
#' Put the imports at the top of the first `lean` chunk of each session.
#' In a Lake project (see [lean_run()]), that can import the project's
#' packages, such as Mathlib.
#'
#' @inheritParams eng_zsh
#' @return The chunk's output, for knitr.
#' @export
eng_lean <- function(options) eng_shell(options, "lean")

#' @rdname eng_lean
#' @export
eng_lean4 <- function(options) eng_shell(options, "lean")

#' Color Lean code
#'
#' Pandoc, which colors the code in R Markdown and Quarto documents, has no
#' grammar for Lean. conch comes with one, in the KDE format pandoc reads,
#' and this gives its path. It colors `lean` and `lean4` code blocks, in HTML
#' and PDF, and the output conch puts in them reads as comments.
#'
#' In R Markdown, pass it to pandoc in the output format's options:
#'
#' ```yaml
#' output:
#'   html_document:
#'     pandoc_args: !expr c("--syntax-definition", conch::lean_syntax())
#' ```
#'
#' Quarto's options can't run R, so copy the file next to the document once,
#' with `file.copy(conch::lean_syntax(), ".")`, and name it there:
#'
#' ```yaml
#' syntax-definitions:
#'   - lean.xml
#' ```
#'
#' @return The path of the grammar, a file named `lean.xml`.
#' @export
#' @examples
#' lean_syntax()
lean_syntax <- function() system.file("syntax", "lean.xml", package = "conch")

cache_lean <- function(options) cache_shell(options, "lean")

# Where to find lean when neither engine.path nor options(conch.lean) says.
# (An R started from the Dock or the Finder doesn't have ~/.elan/bin on its
# PATH.)
lean_path <- function() {
  elan <- Sys.getenv("ELAN_HOME")
  candidates <- c(
    unname(Sys.which("lean")),
    if (nzchar(elan)) file.path(elan, "bin", exe("lean")),
    file.path("~/.elan/bin", exe("lean"))
  )
  found <- Filter(nzchar, vapply(candidates, lean_in, "", USE.NAMES = FALSE))
  if (!length(found)) {
    stop(
      "can't find Lean; install it with elan, or set `options(conch.lean = )` ",
      "to the path of lean",
      call. = FALSE
    )
  }
  found[1]
}

# The lean a path names: the path itself, or bin/lean in a folder such as
# ~/.elan or a toolchain's. "" if there's none.
lean_in <- function(path) {
  path <- expand_home(path)
  if (!nzchar(path) || !file.exists(path)) return("")
  if (!dir.exists(path)) return(path)
  inside <- file.path(path, "bin", exe("lean"))
  if (file.exists(inside) && !dir.exists(inside)) inside else ""
}

# The lake that goes with a lean: the one next to it (elan puts both in
# ~/.elan/bin), or else lake on the PATH.
lake_for <- function(lean) {
  lake <- file.path(dirname(lean), exe("lake"))
  if (file.exists(lake)) return(lake)
  found <- unname(Sys.which("lake"))
  if (!nzchar(found)) stop("can't find lake, to run Lean in the Lake project", call. = FALSE)
  found
}

lean_goals <- function(goals = NULL) {
  goals <- goals %||% getOption("conch.lean.goals", FALSE)
  if (!isTRUE(goals) && !isFALSE(goals)) stop("`goals` must be TRUE or FALSE", call. = FALSE)
  goals
}

# The Lake project a new session runs in: the folder
# options(conch.lean.project) names (FALSE for none), or else the folder
# with a lakefile, `dir` or the nearest one above it. NULL for none.
lean_project <- function(dir = getwd()) {
  opt <- getOption("conch.lean.project")
  if (isFALSE(opt)) return(NULL)
  if (!is.null(opt)) {
    project <- normalizePath(expand_home(opt), winslash = "/", mustWork = FALSE)
    if (!is_lake_project(project)) {
      stop(
        "`options(conch.lean.project)` names ", opt,
        ", which has no lakefile.lean or lakefile.toml",
        call. = FALSE
      )
    }
    return(project)
  }
  dir <- normalizePath(dir, winslash = "/", mustWork = FALSE)
  repeat {
    if (is_lake_project(dir)) return(dir)
    up <- dirname(dir)
    if (up == dir) return(NULL)
    dir <- up
  }
}

is_lake_project <- function(dir) {
  any(file.exists(file.path(dir, c("lakefile.lean", "lakefile.toml"))))
}

# Start a session's Lean, and wait until conch.lean says it's ready for code.
# (Lean first elaborates conch.lean itself, which a version of Lean too old
# for it fails to do.) In a Lake project, lake starts Lean in the project's
# folder, where elan finds the project's version of Lean; conch.lean then
# moves to R's working directory, CONCH_WD.
start_lean <- function(session, path, timeout) {
  tok <- basename(tempfile("conch"))
  lean <- shell_path("lean", path)
  project <- lean_project()
  if (is.null(project)) {
    cmd <- lean
    args <- shell_args("lean")
    wd <- getwd()
  } else {
    cmd <- lake_for(lean)
    args <- c("env", "lean", shell_args("lean"))
    wd <- project
  }
  env <- c("current", CONCH_WD = getwd(), CONCH_TOKEN = tok)
  p <- processx::process$new(
    cmd, args, env = env,
    stdin = "|", stdout = "|", stderr = "2>&1",
    wd = wd, cleanup = TRUE, cleanup_tree = TRUE
  )
  out <- ""
  start <- Sys.time()
  repeat {
    p$poll_io(200)
    new <- p$read_output()
    out <- paste0(out, new)
    if (grepl(paste0("\n", tok, ":ready\n"), out, fixed = TRUE)) break
    problem <- if (!nzchar(new) && !p$is_alive()) {
      lean_start_failure(p$get_exit_status(), lean, project, wd)
    } else if (as.numeric(difftime(Sys.time(), start, units = "secs")) > timeout) {
      sprintf("Lean didn't start within %s seconds", format(timeout))
    }
    if (!is.null(problem)) {
      try(p$kill_tree(), silent = TRUE)
      p$kill()
      stop(problem, with_output(out), call. = FALSE)
    }
  }
  assign(session, p, envir = sessions$lean)
  p
}

# Why a session's Lean exited as it started: name the version of Lean, which
# conch.lean may be too old (or too new) for.
lean_start_failure <- function(status, lean, project, wd) {
  version <- tryCatch(
    trimws(processx::run(lean, "--version", wd = wd, timeout = 60, error_on_status = FALSE)$stdout),
    error = function(e) ""
  )
  paste0(
    sprintf("Lean exited with status %d as it started", status),
    if (!is.null(project)) paste0(" (in the Lake project ", project, ")"),
    "; conch needs Lean 4.25 or later",
    if (nzchar(version)) paste0(", and this is ", sub("\n.*", "", version))
  )
}

# Run `lines` in a session. conch.lean reports where each command starts, and
# each one's output comes back separately, in `units`. With `hold`, the
# output comes back as one piece.
run_lean <- function(lines, session = "default", timeout = Inf, path = NULL,
                     opts = list(), hold = FALSE) {
  p <- get_session("lean", session, path, timeout)
  # The file's random name doubles as the token in the markers, as for shells.
  file <- tempfile("conch", fileext = ".lean")
  on.exit(unlink(file), add = TRUE)
  tok <- sub("[.]lean$", "", basename(file))
  write_code(lines, file)
  width <- as.integer(opts$width %||% getOption("width", 80L))
  goals <- as.integer(isTRUE(opts$goals))
  p$write_input(paste0(paste(tok, width, goals, file, sep = "\t"), "\n"))
  res <- read_result(p, tok, timeout)
  # (status 4: conch.lean failed, so this session can't be trusted)
  if (res$state == "done" && res$status == 4) res$state <- "broken"
  if (res$state != "done") forget_session("lean", session)

  units <- lean_units(res$output, tok, length(lines))
  # Every command runs, so all of them are done, unless the run stopped in
  # the last one.
  done <- length(units$starts) - as.integer(res$state != "done")
  if (hold) {
    done <- as.integer(res$state == "done")
    units$outputs <- paste(units$outputs, collapse = "")
    units$starts <- 1L
  }
  res$output <- paste(units$outputs, collapse = "")
  res$units <- units$outputs
  res$done <- done
  res$lines <- lines
  res$starts <- units$starts
  res$timeout <- timeout
  res$shell <- "lean"
  res$tok <- tok
  res
}

# Split a run's output at conch.lean's markers, "\n<tok>:at:<row>\n": one
# piece per command, starting at that row of the code. The first marker comes
# before the header, at row 1. A row at or before the one before it (a
# command on the same line as the one before), or past the end of the code,
# adds to the piece before it.
lean_units <- function(x, tok, n) {
  m <- gregexpr(paste0("\n", tok, ":at:([0-9]+)\n"), x, perl = TRUE)[[1]]
  # (no marker: the run failed before it started)
  if (m[1] == -1) return(list(starts = 1L, outputs = x))
  cs <- attr(m, "capture.start")
  rows <- as.integer(substring(x, cs, cs + attr(m, "capture.length") - 1))
  texts <- substring(x, m + attr(m, "match.length"), c(m[-1] - 1L, nchar(x)))
  # (output before the first marker, should there be any, goes first)
  texts[1] <- paste0(substr(x, 1, m[1] - 1), texts[1])
  starts <- 1L
  outputs <- texts[1]
  for (i in seq_along(rows)[-1]) {
    k <- length(starts)
    if (rows[i] <= starts[k] || rows[i] > n) {
      outputs[k] <- paste0(outputs[k], texts[i])
    } else {
      starts <- c(starts, rows[i])
      outputs <- c(outputs, texts[i])
    }
  }
  list(starts = starts, outputs = outputs)
}

lean_failure <- function(res) {
  switch(res$state,
    timeout = sprintf(paste(
      "lean didn't finish within %s seconds, so conch killed the session;",
      "its definitions and other state are gone"
    ), format(res$timeout)),
    died = sprintf(paste(
      "the lean session ended with exit status %d (`IO.Process.exit`, or a crash",
      "such as a stack overflow), so its definitions and other state are gone"
    ), res$status),
    broken = "conch's Lean driver failed; this version of Lean may be too new for it",
    "lean reported errors"
  )
}
