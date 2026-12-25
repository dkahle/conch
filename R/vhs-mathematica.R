# Starting a Wolfram kernel where a session is, for a vhs chunk with
# `shell: mathematica` or `shell: wolfram`. The recording needs a kernel of its
# own, while the session's still runs.

# bash turns into a text kernel, which loads inst/start.wl after its banner.
# (Like a session, it skips the user's init.m.)
mathematica_start <- function(session, dir, colors = TRUE) {
  program <- if (is_live("mathematica", session)) mathematica_state(session, dir)
  program <- program %||% find_program(shell_path("mathematica"))
  check_kernel(program)
  load <- sprintf("Get[%s];", wl_quote(system.file("start.wl", package = "conch")))
  bash_start(dir = dir, colors = colors, c(
    paste0("\\export CONCH_STATE=", sh_quote(dir)),
    paste("\\exec", sh_quote(program), "-noinit -run", sh_quote(load))
  ))
}

# Have the session write down what it has set up, in files for start.wl; return
# the path of its kernel. This goes around run_wolfram(), whose code would count
# as the session's own, in its history and line numbers.
mathematica_state <- function(session, dir) {
  p <- sessions$mathematica[[session]]
  tok <- basename(tempfile("conch"))
  p$write_input(paste0(sprintf(
    "Block[{$Context = \"Conch`Private`\", $ContextPath = {\"System`\"}}, Get[%s]]; Conch`Private`save[%s, %s];",
    wl_quote(system.file("state.wl", package = "conch")), wl_quote(dir), wl_quote(tok)
  ), "\n"))
  res <- read_result(p, tok, Inf)
  if (res$state != "done") forget_session("mathematica", session)
  if (res$state != "done" || res$status != 0) {
    stop("couldn't copy the mathematica session", with_output(trimws(res$output)), call. = FALSE)
  }
  # (its definitions are in a format that only the same version reads)
  program <- readLines(file.path(dir, "kernel"), n = 1, encoding = "UTF-8", warn = FALSE)
  if (file.exists(program)) program
}

# A license limits how many kernels run at once, and one too many asks for an
# activation key, which a recording would wait for in vain. So see first that
# one more can start; -noprompt keeps it from asking. Once is enough, until
# another session starts.
check_kernel <- function(program) {
  live <- Filter(function(s) is_live("mathematica", s), ls(sessions$mathematica))
  key <- paste(c(program, live), collapse = "\n")
  if (key %in% the$checked_kernels) return(invisible())
  ok <- "conch: a kernel"
  code <- sprintf("WriteString[\"stdout\", %s]; Exit[];", wl_quote(ok))
  res <- processx::run(
    program, c("-noinit", "-noprompt", "-run", code),
    stderr_to_stdout = TRUE, error_on_status = FALSE, timeout = 60
  )
  if (!grepl(ok, res$stdout, fixed = TRUE)) {
    running <- if (length(live)) {
      sprintf(
        paste0(
          ", next to the document's own (%s). A license often allows only two at a time, notebooks included; ",
          "`mathematica_restart()` ends a session"
        ),
        paste(live, collapse = ", ")
      )
    }
    stop(
      "can't start a Wolfram kernel for the recording", running, with_output(trimws(res$stdout)),
      call. = FALSE
    )
  }
  the$checked_kernels <- c(the$checked_kernels, key)
  invisible()
}
