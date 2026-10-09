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
  res <- run_code(code, session, timeout)
  if (res$state != "done") stop(failure(res), with_output(res$output), call. = FALSE)
  if (!intern) {
    cat(res$output)
    return(invisible(res$status))
  }
  out <- split_lines(res$output)
  if (res$status != 0) attr(out, "status") <- res$status
  out
}

run_code <- function(code, session = "default", timeout = Inf, zsh = NULL) {
  p <- get_session(session, zsh)
  # The code goes in a file for zsh to source, never through zsh's stdin.
  # Otherwise a command that reads stdin (cat, read, ssh) would swallow the
  # code after it, and an unterminated quote would leave zsh waiting forever.
  file <- tempfile("conch", fileext = ".zsh")
  writeLines(enc2utf8(as.character(code)), file, useBytes = TRUE)
  on.exit(unlink(file), add = TRUE)
  # The file's random name doubles as the end-of-output marker. (tempfile()
  # leaves R's random number stream alone; sample() would not.)
  tok <- sub("[.]zsh$", "", basename(file))
  cmd <- sprintf(
    "\\builtin source %s </dev/null; \\builtin printf '\\n%%s:%%d\\n' %s $? >&$__conch_fd",
    sh_quote(file), tok
  )
  p$write_input(paste0(cmd, "\n"))  # write_input() doesn't add the newline
  res <- read_result(p, tok, timeout)
  if (res$state != "done") forget_session(session)
  res$output <- tidy_output(res$output, file, tok, cmd)
  res$timeout <- timeout
  res
}

# Collect output until the marker line "\n<tok>:<exit status>\n" shows up.
read_result <- function(p, tok, timeout) {
  marker <- paste0("\n", tok, ":(-?[0-9]+)\n")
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

tidy_output <- function(x, file, tok, cmd) {
  # `set -v` echoes conch's command line
  if (startsWith(x, paste0(cmd, "\n"))) x <- substring(x, nchar(cmd) + 2)
  # `set -x` traces conch's two commands on either side of the chunk's own
  x <- sub(paste0("^\\+[^\n]*> (builtin )?source [^\n]*", tok, "[^\n]*\n"), "", x)
  x <- sub(paste0("\\+[^\n >]*> (builtin )?printf [^\n]*", tok, "[^\n]*\n$"), "", x)
  # zsh names the temp file in messages and traces; say "zsh", as `zsh -c` does
  gsub(file, "zsh", x, fixed = TRUE)
}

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
