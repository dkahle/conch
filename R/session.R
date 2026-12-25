# Live shell processes, by shell and session name. Like R's own variables,
# they last as long as the R process, so every `quarto render` starts with
# fresh shells.
sessions <- list(
  zsh = new.env(parent = emptyenv()),
  bash = new.env(parent = emptyenv()),
  mathematica = new.env(parent = emptyenv()),
  macaulay2 = new.env(parent = emptyenv()),
  matlab = new.env(parent = emptyenv()),
  lean = new.env(parent = emptyenv())
)

# (`timeout` only matters to MATLAB and Lean, which conch waits for as they
# start)
get_session <- function(shell, session = "default", path = NULL, timeout = Inf) {
  check_session(session)
  p <- sessions[[shell]][[session]]
  if (!is.null(p) && p$is_alive()) return(p)
  if (shell == "matlab") return(start_matlab(session, path, timeout))
  if (shell == "lean") return(start_lean(session, path, timeout))
  program <- shell_path(shell, path)
  if (shell %in% c("zsh", "bash") && is_windows()) {
    the$groups[[shell]][[session]] <- list(program = program, file = temp_path("conch-group"))
  }
  command <- c(program, shell_args(shell))
  env <- shell_env(shell)
  if (shell == "macaulay2") {
    the$m2_programs[[session]] <- program
    the$m2_logs[[session]] <- new_m2_log()
    if (in_wsl(program)) {
      command <- wsl_command(program, shell_args(shell))
      env <- wsl_env()
    }
  }
  p <- processx::process$new(
    command[1], command[-1], env = env,
    stdin = "|", stdout = "|", stderr = "2>&1",
    wd = getwd(), cleanup = TRUE, cleanup_tree = TRUE
  )
  p$write_input(paste0(shell_init(shell, session), "\n"))
  assign(session, p, envir = sessions[[shell]])
  p
}

forget_session <- function(shell, session) {
  p <- sessions[[shell]][[session]]
  if (is.null(p)) return(invisible())
  # the whole tree, so a hung command or a background job goes too
  if (shell %in% c("zsh", "bash")) kill_group(shell, session)
  try(p$kill_tree(), silent = TRUE)
  p$kill()
  rm(list = session, envir = sessions[[shell]])
  invisible()
}

restart <- function(shell, session) {
  for (s in session %||% ls(sessions[[shell]])) forget_session(shell, s)
  invisible()
}

#' Restart shell sessions
#'
#' Kills the shell process (or Wolfram kernel, M2 process, MATLAB or Lean)
#' behind a session. The next chunk or call that uses the session starts a
#' fresh one.
#'
#' Sessions otherwise last as long as the R process. `quarto render` and the
#' RStudio Render and Knit buttons use a new R process each time, so every
#' render starts fresh. If you render repeatedly from one R console, call
#' `zsh_restart(NULL)`, `bash_restart(NULL)`, `mathematica_restart(NULL)`,
#' `macaulay2_restart(NULL)`, `matlab_restart(NULL)` and `lean_restart(NULL)`
#' between renders to get the same.
#'
#' @param session Session names. `NULL` restarts every session of that shell.
#' @return `NULL`, invisibly.
#' @export
zsh_restart <- function(session = "default") restart("zsh", session)

#' @rdname zsh_restart
#' @export
bash_restart <- function(session = "default") restart("bash", session)
