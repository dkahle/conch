# Macaulay2 sessions. M2 isn't a shell either, so, as for the Wolfram kernel,
# these stand in for the shell pieces in shells.R, run.R and split.R. conch
# sends a run two lines that call conch'run and conch'end from inst/init.m2.
# M2 reads the code from a file as if it were typed at its prompt, so its own
# parser finds the statements; the prompts mark where each one starts, and
# conch takes out M2's echo of the code. Sessions, timeouts and read_result()
# are shared with the shells.

#' Run code in a persistent Macaulay2 session
#'
#' Sends Macaulay2 code to a long-lived M2 process, so the rings, ideals and
#' functions it defines are still there for the next call. This is what
#' `macaulay2` chunks use. M2 reads the code as if it were typed at its
#' prompt: each statement's result prints as M2 shows it, `o5 = ...`, with
#' the result's type on an `o5 : ...` line, and the numbers go on from the
#' last call, so later code can use `o5` and `oo`. A trailing `;` hides the
#' value. An error stops the code there.
#'
#' M2 is found from `options(conch.macaulay2 = )` (the M2 program, or the
#' directory it's installed in), then `M2` on the `PATH`, then the usual
#' install locations: Homebrew's, `/usr/bin`, and Macaulay2's own Mac
#' installs (`/Applications/Macaulay2-1.21`), newest first.
#' It starts with `-q`, so it skips your `init.m2` and the packages installed
#' in your home directory, and a document renders the same on any machine.
#'
#' Macaulay2 has no Windows version, so on Windows, conch runs the `M2` that's
#' installed in WSL, the Windows Subsystem for Linux, in your default
#' distribution. To use another, name it as Windows does, as in
#' `options(conch.macaulay2 = "//wsl.localhost/Ubuntu/usr/bin/M2")`. The
#' code still runs in R's working directory, but Linux has its own names for
#' full paths: `C:/Users/you` is `/mnt/c/Users/you`.
#'
#' @param code Macaulay2 code, as a string or a character vector of lines.
#' @param form How results print: `"standard"` (as at M2's prompt), `"net"`
#'   (the value alone, in 2D), `"string"` (the value on one line, from
#'   `toString`) or `"tex"` (TeX, from `texMath`). The default comes from
#'   `getOption("conch.macaulay2.form", "standard")`.
#' @inheritParams zsh_run
#' @return The exit status: 0, or 1 if the code stopped at an error. With
#'   `intern = TRUE`, the output lines, with a `"status"` attribute when the
#'   status isn't 0.
#' @export
#' @examples
#' \dontrun{
#' macaulay2_run("R = QQ[x, y]")
#' macaulay2_run("ideal(x^2, x*y)")
#' macaulay2_run("(x + y)^3", form = "string")
#' macaulay2_restart()
#' }
macaulay2_run <- function(code, session = "default", intern = FALSE,
                          timeout = getOption("conch.timeout", Inf), form = NULL) {
  res <- run_m2(as_lines(code), session, timeout, opts = list(form = m2_form(form)))
  finish_run(res, intern)
}

#' @rdname zsh_restart
#' @order 4
#' @export
macaulay2_restart <- function(session = "default") restart("macaulay2", session)

#' The knitr engine for Macaulay2 chunks
#'
#' Loading conch makes this knitr's `macaulay2` engine, and `m2` another name
#' for it; both share the same sessions. Every `macaulay2` or `m2` chunk then
#' runs in one long-lived M2 process (see [macaulay2_run()]), and each
#' statement's output appears right after its code.
#'
#' Besides the options shell chunks take (`session`, `timeout`, `error`,
#' `engine.path`, see [eng_zsh()]), these chunks understand `form`: how
#' results print, `"standard"` (the default, as at M2's prompt), `"net"` (the
#' value alone, in 2D), `"string"` (on one line) or `"tex"` (typeset as
#' display math). `options(conch.macaulay2.form = )` changes the default.
#'
#' Output follows the chunk's `comment` option in Macaulay2's terms: with a
#' prefix set (knitr's `##`, or `#>`), output lines start with `--` instead,
#' so the code and its output read as valid Macaulay2. With `comment: ""`
#' (Quarto's default), output appears as it is.
#'
#' An error stops the chunk, and the render unless `error` is `TRUE`. Then
#' the error shows after the statement that failed, and the code after it
#' shows without output, since M2 stops reading at an error. Messages give
#' positions as `stdio:<line>:<column>`, counting lines from the top of the
#' chunk the code is in.
#'
#' @inheritParams eng_zsh
#' @return The chunk's output, for knitr.
#' @export
eng_macaulay2 <- function(options) eng_shell(options, "macaulay2")

#' @rdname eng_macaulay2
#' @export
eng_m2 <- function(options) eng_shell(options, "macaulay2")

#' Color Macaulay2 code
#'
#' Pandoc, which colors the code in R Markdown and Quarto documents, has no
#' grammar for Macaulay2. conch comes with one, in the KDE format pandoc
#' reads, and this gives its path. It colors `macaulay2` and `m2` code
#' blocks, in HTML and PDF, with M2's own lists of its keywords, types,
#' functions and constants, and the output conch puts in them reads as
#' comments.
#'
#' In R Markdown, pass it to pandoc in the output format's options:
#'
#' ```yaml
#' output:
#'   html_document:
#'     pandoc_args: !expr c("--syntax-definition", conch::macaulay2_syntax())
#' ```
#'
#' Quarto's options can't run R, so copy the file next to the document once,
#' with `file.copy(conch::macaulay2_syntax(), ".")`, and name it there:
#'
#' ```yaml
#' syntax-definitions:
#'   - macaulay2.xml
#' ```
#'
#' @return The path of the grammar, a file named `macaulay2.xml`.
#' @export
#' @examples
#' macaulay2_syntax()
macaulay2_syntax <- function() system.file("syntax", "macaulay2.xml", package = "conch")

cache_macaulay2 <- function(options) cache_shell(options, "macaulay2")

# Where to find M2 when neither engine.path nor options(conch.macaulay2) says.
# (An R started from the Dock or the Finder doesn't have Homebrew's bin on
# its PATH.)
m2_path <- function() {
  candidates <- c(
    unname(Sys.which("M2")),
    "/opt/homebrew/bin/M2", "/usr/local/bin/M2", "/usr/bin/M2",
    mac_m2s()
  )
  found <- Filter(nzchar, vapply(candidates, m2_in, "", USE.NAMES = FALSE))
  if (!length(found) && is_windows()) found <- Filter(nzchar, wsl_which("M2"))
  if (!length(found)) {
    stop(
      "can't find Macaulay2; ",
      if (is_windows()) "install it in WSL, the Windows Subsystem for Linux, or ",
      "set `options(conch.macaulay2 = )` to the path of M2",
      call. = FALSE
    )
  }
  found[1]
}

# What a session's M2 calls a file: its path, or in WSL, Linux's name for it.
m2_sees <- function(path, session) {
  program <- the$m2_programs[[session]]
  if (!is.null(program) && in_wsl(program)) wsl_path(path, program) else path
}

# The M2 a path names: the path itself, or bin/M2 in an install directory.
# "" if there's none.
m2_in <- function(path) {
  path <- path.expand(path)
  if (!nzchar(path) || !file.exists(path)) return("")
  if (!dir.exists(path)) return(path)
  inside <- file.path(path, "bin", "M2")
  if (file.exists(inside) && !dir.exists(inside)) inside else ""
}

# Macaulay2's own Mac installs, such as /Applications/Macaulay2-1.21, newest
# first.
mac_m2s <- function(roots = c("/Applications", "~/Applications")) {
  dirs <- list.files(path.expand(roots), pattern = "^Macaulay2-[0-9.]+$", full.names = TRUE)
  version <- numeric_version(sub("^Macaulay2-", "", basename(dirs)), strict = FALSE)
  dirs <- dirs[!is.na(version)]
  dirs[order(version[!is.na(version)], decreasing = TRUE)]
}

m2_form <- function(form = NULL) {
  form <- form %||% getOption("conch.macaulay2.form", "standard")
  forms <- c("standard", "net", "string", "tex")
  ok <- is.character(form) && length(form) == 1 && form %in% forms
  if (!ok) stop('`form` must be "standard", "net", "string" or "tex"', call. = FALSE)
  form
}

# A Macaulay2 string literal.
m2_quote <- function(x) paste0('"', gsub('(["\\\\])', "\\\\\\1", x), '"')

# Run `lines` in a session. Each statement's output comes back separately, in
# `units`, starting where M2's prompts say it does. With `hold`, the output
# comes back as one piece. TeX records stay in `units`, for the engine;
# `output` has them as plain text.
run_m2 <- function(lines, session = "default", timeout = Inf, path = NULL,
                   opts = list(form = "standard"), hold = FALSE) {
  p <- get_session("macaulay2", session, path)
  # The file's random name doubles as the token in the markers, as for shells.
  file <- tempfile("conch", fileext = ".m2")
  on.exit(unlink(file), add = TRUE)
  tok <- sub("[.]m2$", "", basename(file))
  write_code(lines, file)
  width <- as.integer(opts$width %||% getOption("width", 80L))
  # (in parentheses, so it's one statement, which an error stops)
  run <- sprintf(
    "(conch'start(%s, %s, %d); input %s; conch'done());",
    m2_quote(tok), m2_quote(opts$form), width, m2_quote(m2_sees(file, session))
  )
  # (if init.m2 didn't load, the end line still ends the run, with status 4)
  end <- sprintf(
    '(try conch\'end %1$s else stdio << "\\n" << %1$s << ":end:4\\n" << flush);', m2_quote(tok)
  )
  began <- Sys.time()
  p$write_input(paste0(run, "\n", end, "\n"))
  res <- read_result(p, tok, timeout)
  # (status 3: the code ran `exit` or `restart`, which ends the session)
  if (res$state == "done" && res$status == 3) res$state <- "ended"
  if (res$state == "done" && res$status == 4) res$state <- "broken"
  if (res$state != "done") forget_session("macaulay2", session)
  # (for a recording of the session; see vhs-macaulay2.R)
  seconds <- as.numeric(difftime(Sys.time(), began, units = "secs"))
  if (res$state == "done") log_m2(session, lines, res$status == 0, seconds)

  stopped <- res$state != "done" || res$status != 0
  units <- m2_units(res$output, tok, length(lines), end, stopped)
  if (hold) {
    units$done <- as.integer(!stopped)
    units$outputs <- paste(units$outputs, collapse = "")
    units$starts <- 1L
  }
  res$output <- record_text(paste(units$outputs, collapse = ""), tok)
  res$units <- units$outputs
  res$done <- units$done
  res$lines <- lines
  res$starts <- units$starts
  res$timeout <- timeout
  res$shell <- "macaulay2"
  res$tok <- tok
  res
}

# Split a run's output at M2's input prompts, "\n<tok>:at:<row>\n": one piece
# per statement, starting at that row of the code. `stopped` says the run
# ended early, at an error or a timeout, in the last statement M2 prompted
# for.
m2_units <- function(x, tok, n, end, stopped = FALSE) {
  # M2 echoes what it reads on stdin, conch's end line included
  x <- sub(paste0(rx_escape(end), "\n$"), "", x)
  m <- gregexpr(paste0("\n", tok, ":at:([0-9]+)\n"), x, perl = TRUE)[[1]]
  # (no prompt: M2 never started on the file)
  if (m[1] == -1) return(list(starts = 1L, outputs = m2_tidy(x), done = 0L))
  cs <- attr(m, "capture.start")
  rows <- as.integer(substring(x, cs, cs + attr(m, "capture.length") - 1))
  # What comes before the first prompt is M2's echo of conch's own lines.
  texts <- substring(x, m + attr(m, "match.length"), c(m[-1] - 1L, nchar(x)))
  # M2 prompts once more at the end of the file, for nothing, and ends the
  # line.
  past <- rows > n
  if (any(past)) {
    k <- max(1L, which(past)[1] - 1L)
    texts[k] <- paste0(texts[k], sub("^\n", "", paste(texts[past], collapse = "")))
    rows <- rows[!past]
    texts <- texts[!past]
  }
  pieces <- lapply(texts, m2_unecho, tok = tok)
  outputs <- vapply(pieces, `[[`, "", "output")
  starts <- rows
  done <- length(rows)
  if (stopped) {
    done <- done - 1L
    # M2 stops reading at an error, so the code after the statement that
    # failed is a piece of its own, with no output
    after <- rows[length(rows)] + pieces[[length(pieces)]]$size
    if (after <= n) {
      starts <- c(starts, after)
      outputs <- c(outputs, "")
    }
  }
  list(starts = starts, outputs = m2_tidy(outputs), done = done)
}

# One statement's output, without M2's echo of its code: the line after the
# input prompt, and each line after a continuation prompt, "<tok>:c:".
# `size` is the number of lines in the statement, the ones M2 read before
# the statement printed anything. (After a syntax error, M2 reads and echoes
# the rest of the file, but runs none of it.) Each result M2 prints starts
# with a blank line, to set it off from the code at the prompt; a chunk's
# output doesn't need that.
m2_unecho <- function(x, tok) {
  lines <- strsplit(x, "\n", fixed = TRUE)[[1]]
  if (!length(lines)) return(list(output = "", size = 1L))
  echo <- c(TRUE, startsWith(lines[-1], paste0(tok, ":c:")))
  size <- if (all(echo)) length(echo) else which(!echo)[1] - 1L
  out <- lines[!echo]
  output <- if (length(out)) paste0(paste(out, collapse = "\n"), if (endsWith(x, "\n")) "\n")
  list(output = sub("^\n", "", output %||% ""), size = size)
}

# Make messages name "stdio", as they do at M2's prompt, rather than conch's
# temp files, and drop the backtrace lines that point at conch's own line on
# stdio. (Code from a chunk never comes from stdio.)
m2_tidy <- function(x) {
  x <- gsub("(?m)^stdio:[0-9]+:[0-9]+:[^\n]*: --back ?trace[^\n]*(?:\n|$)", "", x, perl = TRUE)
  gsub("[^][\\s\":]*conch[0-9a-f]+[.]m2", "stdio", x, perl = TRUE)
}

m2_failure <- function(res) {
  switch(res$state,
    timeout = sprintf(paste(
      "macaulay2 didn't finish within %s seconds, so conch killed the session;",
      "its variables and other state are gone"
    ), format(res$timeout)),
    ended = paste(
      "the macaulay2 session ended (`exit`, `quit` or `restart`),",
      "so its variables and other state are gone"
    ),
    broken = "conch couldn't set up its macaulay2 session; this version of M2 may be too old or too new",
    died = sprintf(paste(
      "the macaulay2 session ended with exit status %d (a crash?),",
      "so its variables and other state are gone"
    ), res$status),
    "macaulay2 stopped at an error"
  )
}
