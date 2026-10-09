# Live zsh processes, by session name. Like R's own variables, they last as
# long as the R process, so every `quarto render` starts with fresh shells.
sessions <- new.env(parent = emptyenv())

get_session <- function(session = "default", zsh = NULL) {
  check_session(session)
  p <- sessions[[session]]
  if (!is.null(p) && p$is_alive()) return(p)
  # -f skips startup files, so a document renders the same on any machine
  p <- processx::process$new(
    zsh %||% getOption("conch.zsh", "zsh"), "-f",
    stdin = "|", stdout = "|", stderr = "2>&1",
    wd = getwd(), cleanup = TRUE, cleanup_tree = TRUE
  )
  # A private copy of stdout for the end-of-output marker, so a chunk that
  # runs `exec >file` can't swallow the marker and hang the render.
  p$write_input("exec {__conch_fd}>&1; typeset -r __conch_fd\n")
  assign(session, p, envir = sessions)
  p
}

forget_session <- function(session) {
  p <- sessions[[session]]
  if (is.null(p)) return(invisible())
  # the whole tree, so a hung command or a background job goes too
  try(p$kill_tree(), silent = TRUE)
  p$kill()
  rm(list = session, envir = sessions)
  invisible()
}

#' Restart zsh sessions
#'
#' Kills the zsh process behind a session. The next chunk or call that uses
#' the session starts a fresh shell.
#'
#' Sessions otherwise last as long as the R process. `quarto render` and the
#' RStudio Render and Knit buttons use a new R process each time, so every
#' render starts fresh. If you render repeatedly from one R console, call
#' `zsh_restart(NULL)` between renders to get the same.
#'
#' @param session Session names. `NULL` restarts every session.
#' @return `NULL`, invisibly.
#' @export
zsh_restart <- function(session = "default") {
  for (s in session %||% ls(sessions)) forget_session(s)
  invisible()
}
