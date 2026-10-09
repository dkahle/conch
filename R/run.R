#' Run zsh code in a persistent session
#'
#' Sends `code` to a long-lived zsh process, so the variables, functions,
#' aliases, options and working directory it sets are still there for the
#' next call. This is what `zsh` chunks use.
#'
#' @param code zsh code, as a string or a character vector of lines.
#' @param session Session name. Each name is a separate zsh process.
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
zsh_run <- function(code, session = "default", intern = FALSE,
                    timeout = getOption("conch.timeout", Inf)) {
  res <- run_code(code, session, timeout, complete = command_starts(code)$complete)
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
# command, such as an unterminated heredoc.
run_code <- function(code, session = "default", timeout = Inf, zsh = NULL,
                     starts = 1L, complete = TRUE) {
  lines <- as_lines(code)
  p <- get_session(session, zsh)
  # The code goes in a file for zsh to source, never through zsh's stdin.
  # Otherwise a command that reads stdin (cat, read, ssh) would swallow the
  # code after it, and an unterminated quote would leave zsh waiting forever.
  file <- tempfile("conch", fileext = ".zsh")
  on.exit(unlink(file), add = TRUE)
  # The file's random name doubles as the token in conch's markers. (tempfile()
  # leaves R's random number stream alone; sample() would not.)
  tok <- sub("[.]zsh$", "", basename(file))
  script <- build_script(lines, starts, complete, tok)
  writeLines(enc2utf8(script$text), file, useBytes = TRUE)
  cmd <- sprintf(
    "\\builtin source %s </dev/null; \\builtin printf '\\n%%s:end:%%d\\n' %s $? >&$__conch_fd",
    sh_quote(file), tok
  )
  p$write_input(paste0(cmd, "\n"))  # write_input() doesn't add the newline
  res <- read_result(p, tok, timeout)
  if (res$state != "done") forget_session(session)
  units <- split_units(tidy_output(res$output, file, tok, cmd, script), tok, length(starts))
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
  res
}

# The file zsh sources: the code, with a marker line between commands and one
# at the end (unless the code ends inside an unfinished command, which would
# swallow it). `orig` maps the file's lines back to the code's.
build_script <- function(lines, starts, complete, tok) {
  ends <- c(starts[-1] - 1L, length(lines))
  text <- character()
  orig <- integer()
  marker <- logical()
  for (k in seq_along(starts)) {
    if (k > 1) {
      text <- c(text, mark_line(tok, k - 1))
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
    text <- c(text, mark_line(tok, length(starts), last = TRUE))
    orig <- c(orig, length(lines))
    marker <- c(marker, TRUE)
  }
  list(text = text, orig = orig, marker = marker)
}

# A line that prints the marker "\n<tok>:<j>:<status>\n" after command j, on
# conch's private copy of stdout. It hands $? and $_ on to the next command
# unchanged; the `&&` keeps a failure from tripping `set -e`, and the redirect
# keeps the function out of `set -x` traces. (The `:` that puts $_ back is
# still traced; tidy_output() removes that.) The last marker instead returns
# 0, so that `source` doesn't trip `set -e` when the last command failed in a
# way that wouldn't stop a script, as in `[[ -f x ]] && cat x`.
mark_line <- function(tok, j, last = FALSE) {
  print <- sprintf("\\builtin printf '\\n%%s:%%d:%%d\\n' %s %d $1 >&$__conch_fd", tok, j)
  if (last) return(sprintf("() { %s } $? 2>/dev/null", print))
  sprintf('() { %s; \\return $1 } $? "$_" 2>/dev/null && \\builtin : "$_"', print)
}

# Collect output until the line "\n<tok>:end:<source's status>\n" shows up.
read_result <- function(p, tok, timeout) {
  marker <- paste0("\n", tok, ":end:(-?[0-9]+)\n")
  parts <- character()
  recent <- ""
  start <- Sys.time()
  repeat {
    left <- timeout - as.numeric(difftime(Sys.time(), start, units = "secs"))
    if (left <= 0) {
      return(list(state = "timeout", output = paste(parts, collapse = "")))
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
        output = paste(parts, collapse = "")
      ))
    }
  }
  all <- paste(parts, collapse = "")
  m <- regexec(marker, all)[[1]]
  list(
    state = "done",
    status = as.integer(regmatches(all, list(m))[[1]][2]),
    output = substr(all, 1, m[1] - 1)
  )
}

tidy_output <- function(x, file, tok, cmd, script) {
  # `set -v` echoes conch's command line and marker lines as zsh reads them
  if (startsWith(x, paste0(cmd, "\n"))) x <- substring(x, nchar(cmd) + 2)
  for (m in unique(script$text[script$marker])) {
    x <- gsub(paste0(m, "\n"), "", x, fixed = TRUE)
  }
  # `set -x` traces conch's `source` and `printf`, and the markers' `:`
  x <- sub(paste0("^\\+[^\n]*> (builtin )?source [^\n]*", tok, "[^\n]*\n"), "", x)
  x <- sub(paste0("\\+[^\n >]*> (builtin )?printf [^\n]*", tok, "[^\n]*\n$"), "", x)
  marker_lines <- which(script$marker)
  if (length(marker_lines)) {
    x <- gsub(paste0(
      "\\+", rx_escape(file), ":(", paste(marker_lines, collapse = "|"), ")> [^\n]*\n"
    ), "", x)
  }
  # zsh names the temp file in messages and traces. Say "zsh", as `zsh -c`
  # does, with line numbers that don't count conch's marker lines.
  m <- gregexpr(paste0(rx_escape(file), ":[0-9]+"), x)
  hits <- regmatches(x, m)[[1]]
  if (length(hits)) {
    # (a syntax error found at the end of the file names the line after it)
    n <- pmin(as.integer(substring(hits, nchar(file) + 2)), length(script$orig))
    regmatches(x, m) <- list(paste0("zsh:", script$orig[n]))
  }
  gsub(file, "zsh", x, fixed = TRUE)
}

# Split the output at the markers: one piece per command.
split_units <- function(x, tok, n) {
  outputs <- character(n)
  status <- rep(NA_integer_, n)
  done <- 0L
  pos <- 1L
  m <- gregexpr(paste0("\n", tok, ":([0-9]+):(-?[0-9]+)\n"), x, perl = TRUE)[[1]]
  if (m[1] != -1) {
    cs <- attr(m, "capture.start")
    cl <- attr(m, "capture.length")
    for (i in seq_along(m)) {
      j <- as.integer(substr(x, cs[i, 1], cs[i, 1] + cl[i, 1] - 1))
      status[j] <- as.integer(substr(x, cs[i, 2], cs[i, 2] + cl[i, 2] - 1))
      outputs[j] <- paste0(outputs[j], substr(x, pos, m[i] - 1))
      pos <- m[i] + attr(m, "match.length")[i]
      done <- max(done, j)
    }
  }
  # What follows the last marker belongs to the command that was running when
  # the code stopped (or, after the last command, is late background output).
  k <- min(done + 1L, n)
  outputs[k] <- paste0(outputs[k], substr(x, pos, nchar(x)))
  list(outputs = outputs, status = status, done = done)
}

rx_escape <- function(x) gsub("([][{}()+*^$|\\\\?.])", "\\\\\\1", x)

failure <- function(res) {
  switch(res$state,
    timeout = sprintf(paste(
      "zsh didn't finish within %s seconds, so conch killed the session;",
      "its variables and other state are gone"
    ), format(res$timeout)),
    died = sprintf(paste(
      "the zsh session ended with exit status %d (an `exit`, or a failure",
      "with `set -e` on), so its variables and other state are gone"
    ), res$status),
    sprintf("zsh exited with status %d", res$status)
  )
}

with_output <- function(output) if (nzchar(output)) paste0(":\n", output) else ""
