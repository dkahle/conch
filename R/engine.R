#' The knitr engine for zsh chunks
#'
#' Loading conch makes this knitr's `zsh` engine, in place of the built-in
#' one, which starts a new shell for every chunk. Every `zsh` chunk then runs
#' in one long-lived zsh process (see [zsh_run()]).
#'
#' Besides the usual chunk options (`eval`, `echo`, `include`, `results`,
#' ...), `zsh` chunks understand:
#'
#' * `session`: the session to run in, `"default"` unless you say otherwise.
#'   Each name is a separate zsh process.
#' * `timeout`: seconds to wait before killing the session. Defaults to
#'   `getOption("conch.timeout", Inf)`.
#' * `error`: as with knitr's built-in shell engines, a non-zero exit status
#'   stops the render unless `error` is `TRUE`.
#' * `engine.path`: the zsh to start, e.g. `/opt/homebrew/bin/zsh`. It only
#'   matters for the chunk that starts a session.
#'
#' A cached chunk (`cache: true`) shows its saved output, but conch runs its
#' code again (discarding the output) so later chunks still see its effects.
#'
#' @param options Chunk options, from knitr.
#' @return The chunk's output, for knitr.
#' @export
eng_zsh <- function(options) {
  if (!isTRUE(options$eval)) {
    return(knitr::engine_output(options, options$code, ""))
  }
  res <- run_chunk(options)
  out <- res$output
  if (res$state != "done" || res$status != 0) {
    if (!isTRUE(options$error)) stop(failure(res), with_output(out), call. = FALSE)
    if (res$state != "done") {
      out <- paste0(
        out, if (nzchar(out) && !endsWith(out, "\n")) "\n",
        "Error: ", failure(res), "\n"
      )
    }
  }
  knitr::engine_output(options, options$code, sub("\n$", "", out))
}

run_chunk <- function(options) {
  zsh <- options$engine.path
  if (is.list(zsh)) zsh <- zsh[[options$engine]]
  run_code(
    options$code, options$session %||% "default",
    timeout = options$timeout %||% getOption("conch.timeout", Inf),
    zsh = zsh
  )
}

# knitr calls this instead of the engine when a cached chunk hasn't changed,
# then reuses the saved output. Later chunks still need the chunk's effects
# on the shell (variables, cwd, ...), so run it again and drop the output.
# At cache levels 1 and 2 knitr calls the engine afterwards anyway.
cache_zsh <- function(options) {
  if (isTRUE(options$eval) && (!isTRUE(options$include) || options$cache == 3)) {
    run_chunk(options)
  }
  invisible()
}
