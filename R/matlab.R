# MATLAB sessions. MATLAB isn't a shell either, so, as for the Wolfram kernel,
# these stand in for the shell pieces in shells.R, run.R and split.R: conch
# sends a run one line that calls conch_run from inst/matlab, and MATLAB
# splits the code into statements with its own parser, runs them and prints
# conch's markers itself. Sessions, timeouts and read_result() are shared with
# the shells, but a session starts differently: see start_matlab().

#' Run code in a persistent MATLAB session
#'
#' Sends MATLAB code to a long-lived MATLAB process, so the variables and
#' functions it defines are still there for the next call. This is what
#' `matlab` chunks use. Each top-level statement runs in turn, in the base
#' workspace, as if it were typed at MATLAB's prompt, and its output prints as
#' MATLAB shows it there, without the blank lines at the start and end. A
#' trailing `;` hides a value. An error stops the code there. A function
#' (`function ... end`) can be defined anywhere in the code; code before it
#' can call it, and so can later calls.
#'
#' MATLAB is found from `options(conch.matlab = )` (the `matlab` program, or
#' the app or folder it's installed in), then `matlab` on the `PATH`, then
#' the usual install locations (`/Applications/MATLAB_R2024a.app`,
#' `/usr/local/MATLAB/R2024a`), newest release first. It starts with
#' `-nodisplay`, which takes about half a minute. MATLAB has no way to skip
#' your `startup.m`, so that runs. MATLAB has to start without asking for
#' anything: if it wants you to sign in to your MathWorks account, start it
#' once in a terminal and sign in there.
#'
#' @param code MATLAB code, as a string or a character vector of lines.
#' @inheritParams zsh_run
#' @param timeout Seconds to wait for MATLAB to start, if the session needs
#'   starting, and then for the code to finish. If it takes longer, the
#'   session is killed and its state is lost.
#' @return The exit status: 0, 1 if the code stopped at an error, or 2 if it
#'   has a syntax error, so none of it ran. With `intern = TRUE`, the output
#'   lines, with a `"status"` attribute when the status isn't 0.
#' @export
#' @examples
#' \dontrun{
#' matlab_run("A = magic(4);")
#' matlab_run("A(2, :)")
#' matlab_run(c("sq(3)", "function y = sq(x)", "  y = x.^2;", "end"))
#' matlab_restart()
#' }
matlab_run <- function(code, session = "default", intern = FALSE,
                       timeout = getOption("conch.timeout", Inf)) {
  res <- run_matlab(as_lines(code), session, timeout)
  finish_run(res, intern)
}

#' @rdname zsh_restart
#' @order 5
#' @export
matlab_restart <- function(session = "default") restart("matlab", session)

#' The knitr engine for MATLAB chunks
#'
#' Loading conch makes this knitr's `matlab` engine. Every `matlab` chunk
#' then runs in one long-lived MATLAB process (see [matlab_run()]), and each
#' statement's output appears right after its code, as MATLAB shows it at its
#' prompt, without the blank lines MATLAB puts before and after each value.
#'
#' Besides the options shell chunks take (`session`, `timeout`, `error`,
#' `engine.path`, see [eng_zsh()]), these chunks make figures. Every figure
#' open when the chunk ends becomes one, `fig.width` by `fig.height` inches
#' at `dpi`, in the format `dev` asks for (PNG, SVG, PDF or JPEG), so
#' `fig.cap` and the other figure options work as for R plots. A figure
#' shows after the last statement that ran while it was the current figure:
#' a plot shows with the `title` and labels the statements after it add, and
#' a new `figure` takes over from there. Figures close when the chunk ends.
#'
#' Output follows the chunk's `comment` option in MATLAB's terms: with a
#' prefix set (knitr's `##`, or `#>`), output lines start with `%` instead,
#' so the code and its output read as valid MATLAB. With `comment: ""`
#' (Quarto's default), output appears as it is. Chunk options likewise go on
#' lines that start with `%|`, as in `%| fig-width: 6`; Quarto rejects `#|`
#' in a `matlab` chunk.
#'
#' An error stops the chunk, and the render unless `error` is `TRUE`. Then
#' the error shows after the statement that failed, and the code after it
#' shows without output. MATLAB checks a chunk's syntax before running any
#' of it, so a syntax error means nothing runs. Warnings don't stop anything.
#' Line numbers in the errors and warnings of a function that a chunk
#' defines count from the top of that chunk.
#'
#' MATLAB takes about half a minute to start, which the first chunk of each
#' session waits for; its `timeout` covers that wait, and then the chunk.
#'
#' @inheritParams eng_zsh
#' @return The chunk's output, for knitr.
#' @export
eng_matlab <- function(options) eng_shell(options, "matlab")

cache_matlab <- function(options) cache_shell(options, "matlab")

# Where to find MATLAB when neither engine.path nor options(conch.matlab)
# says. (An R started from the Dock or the Finder may not have it on its
# PATH.)
matlab_path <- function() {
  candidates <- c(unname(Sys.which("matlab")), mac_matlabs(), unix_matlabs())
  found <- Filter(nzchar, vapply(candidates, matlab_in, "", USE.NAMES = FALSE))
  if (!length(found)) {
    stop(
      "can't find MATLAB; set `options(conch.matlab = )` to the path of matlab",
      call. = FALSE
    )
  }
  found[1]
}

# The matlab program a path names: the path itself, or bin/matlab in an app
# bundle or install folder. "" if there's none.
matlab_in <- function(path) {
  path <- path.expand(path)
  if (!nzchar(path) || !file.exists(path)) return("")
  if (!dir.exists(path)) return(path)
  inside <- file.path(path, "bin", "matlab")
  if (file.exists(inside) && !dir.exists(inside)) inside else ""
}

# MATLAB's Mac apps, such as /Applications/MATLAB_R2024a.app, newest release
# first.
mac_matlabs <- function(roots = c("/Applications", "~/Applications")) {
  apps <- list.files(path.expand(roots), pattern = "^MATLAB_R[0-9]{4}[a-z][.]app$", full.names = TRUE)
  apps[order(basename(apps), decreasing = TRUE)]
}

# Linux installs, such as /usr/local/MATLAB/R2024a, newest release first.
unix_matlabs <- function(roots = c("/usr/local/MATLAB", "/opt/MATLAB", "~/MATLAB")) {
  dirs <- list.files(path.expand(roots), pattern = "^R[0-9]{4}[a-z]$", full.names = TRUE)
  dirs[order(basename(dirs), decreasing = TRUE)]
}

# A MATLAB string literal.
ml_quote <- function(x) paste0("'", gsub("'", "''", x, fixed = TRUE), "'")

# Start a session's MATLAB, and wait until it's ready for code. MATLAB reads
# a MathWorks sign-in from stdin when it wants one, so conch writes nothing
# to it until conch_start (in inst/matlab) says it's ready, and gives up as
# soon as MATLAB asks for a sign-in instead. The paths MATLAB needs come in
# environment variables, so they don't have to get through the matlab
# script's handling of its arguments.
start_matlab <- function(session, path, timeout) {
  tok <- basename(tempfile("conch"))
  # the session's own folder, for the functions and classes chunks define
  dir <- tempfile("conch-matlab")
  dir.create(dir)
  env <- c(
    "current",
    CONCH_MATLAB = system.file("matlab", package = "conch"),
    CONCH_FUNCTIONS = dir,
    CONCH_WD = getwd(),
    CONCH_TOKEN = tok
  )
  program <- shell_path("matlab", path)
  # (for a vhs chunk that records a copy of the session)
  the$matlab_programs[[session]] <- program
  p <- processx::process$new(
    program, shell_args("matlab"), env = env,
    stdin = "|", stdout = "|", stderr = "2>&1",
    wd = getwd(), cleanup = TRUE, cleanup_tree = TRUE
  )
  out <- ""
  start <- Sys.time()
  repeat {
    p$poll_io(200)
    new <- p$read_output()
    out <- paste0(out, new)
    if (grepl(paste0("\n", tok, ":ready\n"), out, fixed = TRUE)) break
    problem <- if (grepl("MathWorks Account", out, fixed = TRUE)) {
      paste(
        "MATLAB wants you to sign in to your MathWorks account. Start it once",
        "in a terminal (`matlab -nodisplay`) and sign in; MATLAB remembers",
        "that, and conch can start it after"
      )
    } else if (grepl(paste0("\n", tok, ":failed:"), out, fixed = TRUE)) {
      "conch couldn't set up its MATLAB session"
    } else if (!nzchar(new) && !p$is_alive()) {
      sprintf("MATLAB exited with status %d as it started", p$get_exit_status())
    } else if (as.numeric(difftime(Sys.time(), start, units = "secs")) > timeout) {
      sprintf("MATLAB didn't start within %s seconds", format(timeout))
    }
    if (!is.null(problem)) {
      try(p$kill_tree(), silent = TRUE)
      p$kill()
      stop(problem, with_output(out), call. = FALSE)
    }
  }
  assign(session, p, envir = sessions$matlab)
  p
}

# Run `lines` in a session. MATLAB reports where each statement starts, and
# each one's output comes back separately, in `units`. With `hold`, the output
# comes back as one piece. Figure records stay in `units`, for the engine.
# (`shell` is "octave" for GNU Octave, which runs a conch_run of its own; see
# octave.R.)
run_matlab <- function(lines, session = "default", timeout = Inf, path = NULL,
                       opts = list(), hold = FALSE, shell = "matlab") {
  p <- get_session(shell, session, path, timeout)
  # The file's random name doubles as the token in the markers, as for shells.
  file <- tempfile("conch", fileext = ".m")
  on.exit(unlink(file), add = TRUE)
  tok <- sub("[.]m$", "", basename(file))
  write_code(lines, file)
  args <- c(
    ml_quote(c(file, tok, opts$figures %||% "", opts$dev %||% "png")),
    sprintf("%.10g", c(opts$fig.width %||% 7, opts$fig.height %||% 7, opts$dpi %||% 72))
  )
  # (If the code has reset MATLAB's path, put conch's folder back; and if
  # conch_run can't run at all, end the run anyway, with status 4.)
  cmd <- paste0(
    "if ~exist('conch_run', 'file'), addpath(getenv('CONCH_", toupper(shell), "')); end, ",
    "try, conch_run(", paste(args, collapse = ", "), "); ",
    "catch, fprintf('%s\\n\\n", tok, ":end:4\\n', lasterr); end"
  )
  p$write_input(paste0(cmd, "\n"))
  res <- read_result(p, tok, timeout)
  if (res$state != "done") forget_session(shell, session)

  out <- res$output
  starts <- 1L
  m <- regexpr(paste0("\n", tok, ":starts:[0-9,]*\n"), out, perl = TRUE)
  if (m != -1) {
    found <- sub(".*:starts:", "", trimws(regmatches(out, m)))
    starts <- suppressWarnings(as.integer(strsplit(found, ",", fixed = TRUE)[[1]]))
    # (what comes before it is MATLAB's prompt, >>)
    out <- substring(out, m + attr(m, "match.length"))
  } else {
    out <- sub("^(>> )+", "", out)
  }
  if (!length(starts) || anyNA(starts)) starts <- 1L
  units <- split_units(out, tok, length(starts))
  outputs <- if (shell == "octave") octave_tidy(units$outputs) else matlab_tidy(units$outputs)
  if (!is.null(opts$figures)) outputs <- matlab_figures(outputs, tok)
  # (so that a statement whose output is all blank lines doesn't part the
  # code around it)
  outputs[!grepl("[^[:space:]]", outputs)] <- ""
  if (hold) {
    units$done <- as.integer(units$done == length(starts))
    outputs <- paste(outputs, collapse = "")
    starts <- 1L
  }
  res$output <- matlab_trim(record_text(paste(outputs, collapse = ""), tok))
  res$units <- outputs
  res$done <- units$done
  res$lines <- lines
  res$starts <- starts
  res$timeout <- timeout
  res$shell <- shell
  res$tok <- tok
  res$fig_dir <- opts$figures
  res
}

# What a chunk asks of MATLAB: where and how to save figures.
matlab_opts <- function(options) {
  dir <- tempfile("conch-figs")
  dir.create(dir)
  list(
    figures = dir,
    dev = figure_dev(options$dev),
    fig.width = options$fig.width[1] %||% 7,
    fig.height = options$fig.height[1] %||% 7,
    dpi = options$dpi %||% 72
  )
}

# Take out what MATLAB writes for a terminal: it wraps a warning in "[\b" and
# "]\b ", and an error it prints itself in "{\b" and "}\b ", which a
# terminal's backspaces hide. A warning's backtrace lists the frames it came
# from, down to conch_run's, since every statement runs from there; keep the
# frames above those, and when there are none (a warning from the statement
# itself), drop the backtrace, as MATLAB's prompt would. Also drop what macOS
# logs from inside MATLAB.
matlab_tidy <- function(x) {
  m <- gregexpr("\\[\b> In [^\b]*\\]\b ?\n?", x, perl = TRUE)
  regmatches(x, m) <- lapply(regmatches(x, m), function(blocks) {
    vapply(blocks, matlab_backtrace, "", USE.NAMES = FALSE)
  })
  x <- gsub("[[{]\b|[]}]\b ?", "", x, perl = TRUE)
  gsub(
    "(?m)^[0-9]{4}-[0-9]{2}-[0-9]{2} [0-9:.]+ MATLAB\\[[0-9:]+\\] [^\n]*(\n|$)", "", x,
    perl = TRUE
  )
}

matlab_backtrace <- function(block) {
  frames <- strsplit(gsub("^\\[\b> |\\]\b ?\n?$", "", block), "\n", fixed = TRUE)[[1]]
  ours <- which(grepl("^In conch_run\\b", frames, perl = TRUE))
  if (length(ours)) frames <- frames[seq_len(ours[1] - 1)]
  if (!length(frames)) return("")
  paste0("> ", paste(frames, collapse = "\n"), "\n")
}

# conch_run names the current figure after every statement. Keep each
# figure's last record, so it shows after the last statement that ran while
# it was the current figure, and drop the records of figures that closed
# before the chunk's end, when the rest were saved.
matlab_figures <- function(outputs, tok) {
  rx <- record_rx(tok, "fig")
  seen <- character()
  for (k in rev(seq_along(outputs))) {
    m <- gregexpr(rx, outputs[k], perl = TRUE)
    recs <- regmatches(outputs[k], m)[[1]]
    if (!length(recs)) next
    files <- sub(rx, "\\2", recs, perl = TRUE)
    keep <- logical(length(recs))
    for (i in rev(seq_along(recs))) {
      keep[i] <- !files[i] %in% seen && file.exists(files[i])
      seen <- c(seen, files[i])
    }
    regmatches(outputs[k], m) <- list(ifelse(keep, recs, ""))
  }
  outputs
}

# MATLAB sets off each value it shows with blank lines, which a piece of
# output doesn't need at its ends.
matlab_trim <- function(x) {
  x <- sub("^([ \t]*\n)+", "", x, perl = TRUE)
  sub("\n([ \t]*\n)+$", "\n", x, perl = TRUE)
}

# The engine's pieces of output, trimmed; any that were only blank lines go.
matlab_pieces <- function(pieces) {
  pieces <- lapply(pieces, function(p) if (is_text(p)) matlab_trim(p) else p)
  Filter(function(p) !is_text(p) || nzchar(p), pieces)
}

matlab_failure <- function(res) {
  switch(res$state,
    timeout = sprintf(paste(
      "matlab didn't finish within %s seconds, so conch killed the session;",
      "its variables and other state are gone"
    ), format(res$timeout)),
    died = sprintf(paste(
      "the matlab session ended with exit status %d (`exit`, `quit` or a crash),",
      "so its variables and other state are gone"
    ), res$status),
    switch(as.character(res$status),
      "1" = "matlab stopped at an error",
      "2" = "matlab found a syntax error, so none of the code ran",
      "4" = "conch couldn't run its MATLAB code; has the code changed MATLAB's path?",
      "5" = "conch's MATLAB code failed; this release of MATLAB may be too old or too new",
      sprintf("matlab stopped with status %d", res$status)
    )
  )
}
