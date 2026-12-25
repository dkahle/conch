# Starting Macaulay2 where a session is, for a vhs chunk with `shell: macaulay2`.
# M2 can't save its rings, ideals and functions, or write them as code that
# makes the same ones again. So conch keeps the code that a session runs, and
# the M2 in the recording runs it again, off camera, before the tape starts.

# What a new session starts with: the folder, and a seed for M2's random
# numbers. (M2 would pick one from the time too, but conch has to know it.)
new_m2_log <- function() {
  list(dir = getwd(), seed = sprintf("%.0f", as.numeric(Sys.time()) * 1e6 + Sys.getpid()), runs = list())
}

# Remember what a session has run, whether it ran to its end, and for how long.
log_m2 <- function(session, lines, ok, seconds) {
  run <- list(lines = lines, ok = ok, seconds = seconds)
  the$m2_logs[[session]]$runs <- c(the$m2_logs[[session]]$runs, list(run))
}

# bash turns into an M2 that loads inst/start.m2.
macaulay2_start <- function(session, dir, colors = TRUE) {
  live <- is_live("macaulay2", session)
  program <- if (live) the$m2_programs[[session]] else shell_path("macaulay2")
  log <- if (live) the$m2_logs[[session]] else list(dir = getwd())
  wsl <- in_wsl(program)
  if (!wsl) {
    if (!nzchar(Sys.which(program))) stop("can't find Macaulay2 at ", program, call. = FALSE)
    program <- unname(Sys.which(program))
  }
  sees <- function(path) if (wsl) wsl_path(path, program) else path

  # The first time took this long, and a busy machine can take longer. (With
  # no code to run, M2 still takes a while to start.)
  seconds <- ceiling(60 + 3 * sum(vapply(log$runs, `[[`, 0, "seconds")))
  state <- file.path(dir, "state")
  m2_replay(log, seconds, state, sees)

  start <- system.file("start.m2", package = "conch")
  problems <- file.path(dir, "problems")
  # (an error in -e would end M2)
  load <- sprintf(
    "try load %s else (%s << %s << endl << close; stdio << \"\\033[H\\033[2J\\033[3J\" << flush)",
    m2_quote(sees(start)), m2_quote(sees(problems)),
    m2_quote("conch couldn't set up M2; this version may be too old or too new")
  )
  args <- c("-q", "--silent", "--no-debug", "-e", load)
  command <- if (wsl) wsl_command(program, args) else c(program, args)
  bash_start(dir = dir, colors = colors, wait = paste0(seconds + 60, "s"), ready = "^\\s*i+[0-9]+ :\\s*$", c(
    paste0("\\export CONCH_STATE=", sh_quote(sees(state)), " CONCH_PROBLEMS=", sh_quote(sees(problems))),
    # (without a terminal, there's no readline to take in the prompt's color)
    "[[ -t 0 && -t 1 ]] || CONCH_PROMPT=",
    # show() and viewHelp would open a browser
    "\\export WWWBROWSER=true",
    # Windows passes only these on to WSL, and Git's bash would change the paths
    if (wsl) "\\export WSLENV=CONCH_STATE:CONCH_PROBLEMS:CONCH_WIDTH:CONCH_PROMPT:WWWBROWSER MSYS_NO_PATHCONV=1",
    paste(
      "\\builtin cd --", sh_quote(log$dir), "2>/dev/null ||",
      "\\builtin echo", sh_quote(paste("the session's folder is gone:", log$dir)), ">>", sh_quote(problems)
    ),
    paste("\\exec", paste(sh_quote(command), collapse = " "))
  ))
}

# Write down a session's code for inst/start.m2: each run in a file of its
# own, next to `state`, which lists them. `sees` gives M2's name for a file.
m2_replay <- function(log, seconds, state, sees = identity) {
  runs <- vapply(seq_along(log$runs), function(i) {
    run <- log$runs[[i]]
    file <- file.path(dirname(state), sprintf("code-%d.m2", i))
    write_code(run$lines, file)
    name <- trimws(c(grep("\\S", run$lines, value = TRUE), "")[1])
    sprintf("(%s, %s, %s)", m2_quote(sees(file)), if (run$ok) "true" else "false", m2_quote(name))
  }, "")
  write_code(sprintf(
    "(%s, %.0f, {%s})", log$seed %||% "null", seconds, paste(runs, collapse = ",\n")
  ), state)
}
