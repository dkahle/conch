#' Run code in a persistent shell session
#'
#' Sends `code` to a long-lived zsh or bash process, so the variables,
#' functions, aliases, options and working directory it sets are still there
#' for the next call. This is what `zsh` and `bash` chunks use.
#'
#' The output is what the program printed, along with any escape codes for
#' colors, which a console that knows them shows as colors.
#'
#' @param code Shell code, as a string or a character vector of lines.
#' @param session Session name. Each name is a separate shell process, and
#'   zsh and bash sessions are separate even when they share a name.
#' @param intern If `FALSE`, print the output and return the exit status
#'   invisibly. If `TRUE`, return the output lines, with a `"status"`
#'   attribute when the exit status isn't 0, as [system()] does.
#' @param timeout Seconds to wait for the code to finish. If it takes longer,
#'   the session is killed and its state is lost.
#' @return The exit status, or the output lines when `intern = TRUE`.
#' @export
#' @examplesIf nzchar(Sys.which("zsh"))
#' zsh_run("greeting=hello")
#' zsh_run('print -r -- "$greeting from zsh $ZSH_VERSION"')
#' zsh_run("print -l a b c", intern = TRUE)
#' zsh_restart()
#' @examplesIf .Platform$OS.type == "unix" && nzchar(Sys.which("bash"))
#' bash_run("greeting=hello")
#' bash_run('echo "$greeting from bash $BASH_VERSION"')
#' bash_restart()
zsh_run <- function(code, session = "default", intern = FALSE,
                    timeout = getOption("conch.timeout", Inf)) {
  shell_run(code, "zsh", session, intern, timeout)
}

#' @rdname zsh_run
#' @export
bash_run <- function(code, session = "default", intern = FALSE,
                     timeout = getOption("conch.timeout", Inf)) {
  shell_run(code, "bash", session, intern, timeout)
}

shell_run <- function(code, shell, session, intern, timeout) {
  complete <- command_starts(code, shell)$complete
  res <- run_code(code, shell, session, timeout, complete = complete)
  finish_run(res, intern)
}

# Print the output and return the status, or return the output lines.
finish_run <- function(res, intern) {
  if (res$state != "done") stop(failure(res), with_output(res$output), call. = FALSE)
  if (!intern) {
    cat(res$output)
    return(invisible(res$status))
  }
  out <- split_lines(res$output)
  if (res$status != 0) attr(out, "status") <- res$status
  out
}

# Run `code` in a session. `starts` are the lines where its top-level commands
# start (see command_starts()); each command's output comes back separately,
# in `units`. `complete` is FALSE when the code ends inside an unfinished
# command, such as an unterminated heredoc. `color` asks programs for color.
run_code <- function(code, shell = "zsh", session = "default", timeout = Inf,
                     path = NULL, starts = 1L, complete = TRUE, color = FALSE) {
  lines <- as_lines(code)
  p <- get_session(shell, session, path)
  # The code goes in a file for the shell to source, never through its stdin.
  # Otherwise a command that reads stdin (cat, read, ssh) would swallow the
  # code after it, and an unterminated quote would leave the shell waiting
  # forever.
  file <- temp_path("conch", fileext = switch(shell, zsh = ".zsh", bash = ".sh"))
  on.exit(unlink(file), add = TRUE)
  # The file's random name doubles as the token in conch's markers. (tempfile()
  # leaves R's random number stream alone; sample() would not.)
  tok <- sub("[.][a-z]+$", "", basename(file))
  script <- build_script(shell, lines, starts, complete, tok)
  write_code(script$text, file)
  # bash names this file in messages from functions it defines, even in later
  # chunks, so keep its line map around
  if (shell == "bash") assign(basename(file), script$orig, envir = the$line_maps)
  cmd <- driver_line(shell, file, tok, color)
  p$write_input(paste0(cmd, "\n"))  # write_input() doesn't add the newline
  res <- read_result(p, tok, timeout)
  if (res$state != "done") forget_session(shell, session)
  out <- tidy_output(shell, res$output, file, tok, cmd, script)
  units <- split_units(out, tok, length(starts))
  if (shell == "bash") {
    units$outputs <- untrace_level(units$outputs, units$flags, units$done, attr(out, "xtrace"))
  }
  # A run that reached the last marker reports the last command's status; one
  # that stopped early (a syntax error, a top-level `return`) reports source's.
  if (res$state == "done" && units$done == length(starts)) {
    res$status <- units$status[length(starts)]
  }
  res$output <- paste(units$outputs, collapse = "")
  res$units <- units$outputs
  res$done <- units$done
  res$lines <- lines
  res$starts <- starts
  res$timeout <- timeout
  res$shell <- shell
  res
}

# The file the shell sources: the code, with a marker line between commands
# and one at the end (unless the code ends inside an unfinished command, which
# would swallow it). `orig` maps the file's lines back to the code's.
build_script <- function(shell, lines, starts, complete, tok) {
  ends <- c(starts[-1] - 1L, length(lines))
  text <- character()
  orig <- integer()
  marker <- logical()
  for (k in seq_along(starts)) {
    if (k > 1) {
      text <- c(text, mark_line(shell, tok, k - 1))
      orig <- c(orig, starts[k])
      marker <- c(marker, TRUE)
    }
    idx <- starts[k]:ends[k]
    text <- c(text, lines[idx])
    orig <- c(orig, idx)
    marker <- c(marker, rep(FALSE, length(idx)))
  }
  if (complete) {
    # end a trailing backslash continuation before the marker
    if (grepl("\\\\$", lines[length(lines)])) {
      text <- c(text, "")
      orig <- c(orig, length(lines))
      marker <- c(marker, TRUE)
    }
    text <- c(text, mark_line(shell, tok, length(starts), last = TRUE))
    orig <- c(orig, length(lines))
    marker <- c(marker, TRUE)
  }
  list(text = text, orig = orig, marker = marker)
}

# Collect output until the line "\n<tok>:end:<source's status>\n" shows up.
read_result <- function(p, tok, timeout) {
  marker <- paste0("\n", tok, ":end:(-?[0-9]+)", if (is_windows()) "\r?", "\n")
  parts <- character()
  # (Windows programs end lines with \r\n)
  output <- function() {
    all <- paste(parts, collapse = "")
    if (is_windows()) gsub("\r\n", "\n", all, fixed = TRUE) else all
  }
  recent <- ""
  start <- Sys.time()
  repeat {
    left <- timeout - as.numeric(difftime(Sys.time(), start, units = "secs"))
    if (left <= 0) {
      return(list(state = "timeout", output = output()))
    }
    p$poll_io(as.integer(1000 * min(left, 0.2)))
    new <- p$read_output()
    if (nzchar(new)) {
      parts <- c(parts, new)
      # search only the tail, so long output doesn't make this quadratic
      recent <- paste0(recent, new)
      if (grepl(marker, recent)) break
      recent <- substring(recent, max(1, nchar(recent) - nchar(tok) - 16))
    } else if (!p$is_alive()) {
      return(list(
        state = "died", status = p$get_exit_status(),
        output = output()
      ))
    }
  }
  all <- output()
  m <- regexec(marker, all)[[1]]
  list(
    state = "done",
    status = as.integer(regmatches(all, list(m))[[1]][2]),
    output = substr(all, 1, m[1] - 1)
  )
}

# Split the output at the markers: one piece per command. bash's markers also
# carry the shell's flags, $-.
split_units <- function(x, tok, n) {
  outputs <- character(n)
  status <- rep(NA_integer_, n)
  flags <- rep(NA_character_, n)
  done <- 0L
  pos <- 1L
  m <- gregexpr(paste0("\n", tok, ":([0-9]+):(-?[0-9]+)(?::([A-Za-z]*))?\n"), x, perl = TRUE)[[1]]
  if (m[1] != -1) {
    cs <- attr(m, "capture.start")
    cl <- attr(m, "capture.length")
    for (i in seq_along(m)) {
      j <- as.integer(substr(x, cs[i, 1], cs[i, 1] + cl[i, 1] - 1))
      status[j] <- as.integer(substr(x, cs[i, 2], cs[i, 2] + cl[i, 2] - 1))
      if (cs[i, 3] > 0) flags[j] <- substr(x, cs[i, 3], cs[i, 3] + cl[i, 3] - 1)
      outputs[j] <- paste0(outputs[j], substr(x, pos, m[i] - 1))
      pos <- m[i] + attr(m, "match.length")[i]
      done <- max(done, j)
    }
  }
  # What follows the last marker belongs to the command that was running when
  # the code stopped (or, after the last command, is late background output).
  k <- min(done + 1L, n)
  outputs[k] <- paste0(outputs[k], substr(x, pos, nchar(x)))
  list(outputs = outputs, status = status, flags = flags, done = done)
}

rx_escape <- function(x) gsub("([][{}()+*^$|\\\\?.])", "\\\\\\1", x)

failure <- function(res) {
  if (identical(res$shell, "mathematica")) return(wolfram_failure(res))
  if (identical(res$shell, "macaulay2")) return(m2_failure(res))
  if (identical(res$shell, "matlab")) return(matlab_failure(res))
  if (identical(res$shell, "lean")) return(lean_failure(res))
  switch(res$state,
    timeout = sprintf(paste(
      "%s didn't finish within %s seconds, so conch killed the session;",
      "its variables and other state are gone"
    ), res$shell, format(res$timeout)),
    died = sprintf(paste(
      "the %s session ended with exit status %d (an `exit`, or a failure",
      "with `set -e` on), so its variables and other state are gone"
    ), res$shell, res$status),
    sprintf("%s exited with status %d", res$shell, res$status)
  )
}

wolfram_failure <- function(res) {
  switch(res$state,
    timeout = sprintf(paste(
      "mathematica didn't finish within %s seconds, so conch killed the kernel;",
      "its definitions and other state are gone"
    ), format(res$timeout)),
    died = if (grepl("No valid password found", res$output, fixed = TRUE)) {
      paste(
        "the Wolfram kernel couldn't get a license",
        "(for a network license, is the license server reachable?)"
      )
    } else {
      sprintf(paste(
        "the mathematica session ended with exit status %d (`Quit[]`, `Exit[]`",
        "or a crash), so its definitions and other state are gone"
      ), res$status)
    },
    switch(as.character(res$status),
      "1" = "mathematica stopped at a syntax error",
      "2" = "the mathematica evaluation was aborted",
      sprintf("mathematica stopped with status %d", res$status)
    )
  )
}

with_output <- function(output) if (nzchar(output)) paste0(":\n", output) else ""
