# Where each top-level command in `lines` starts, and whether the last one is
# complete. The shell's own parser decides, so heredocs, backslash
# continuations, if/for blocks, open quotes and trailing `&&` or `|` all count
# as one command. If the parser doesn't answer, the code runs as one piece.
command_starts <- function(lines, shell = "zsh", path = NULL, session = NULL, timeout = Inf) {
  lines <- as_lines(lines)
  remote <- if (!is.null(session)) get_remote(shell, session)
  if (!is.null(remote)) {
    return(remote_starts(lines, remote, timeout) %||% list(starts = 1L, complete = TRUE))
  }
  file <- temp_path("conch-split")
  write_code(lines, file)
  on.exit(unlink(file), add = TRUE)
  switch(shell,
    zsh = zsh_starts(length(lines), file, path),
    bash = bash_starts(length(lines), file, path)
  ) %||% list(starts = 1L, complete = TRUE)
}

# An interactive zsh prints its PS2 prompt before a line that continues a
# command and its PS1 prompt before a line that starts one. `-n` makes it
# parse without executing anything, and with prompt expansion off it prints
# its default prompts literally, as "%m%# " and "%_> ". (processx runs it
# detached from any terminal, so the prompts come back on stderr.)
zsh_starts <- function(n, file, path) {
  res <- tryCatch(
    processx::run(
      shell_path("zsh", path), zsh_parse_args,
      stdin = file, env = shell_env("zsh"), error_on_status = FALSE, timeout = 60
    ),
    error = function(e) NULL
  )
  if (!is.null(res)) read_zsh_starts(res$stderr, n)
}

zsh_parse_args <- c(
  "-f", "-i", "-n", "-o", "interactive_comments",
  "+o", "bang_hist", "+o", "prompt_percent", "+o", "prompt_sp",
  "+o", "prompt_cr", "+o", "monitor", "+o", "zle"
)

read_zsh_starts <- function(x, n) {
  prompts <- regmatches(x, gregexpr("%m%# |%_> ", x))[[1]]
  if (length(prompts) < n + 1) return()
  new <- prompts[seq_len(n + 1)] == "%m%# "
  list(starts = unique(c(1L, which(new[seq_len(n)]))), complete = new[n + 1])
}

# bash ignores -n when it's interactive, so the zsh trick won't do. Instead,
# split.bash has a non-interactive bash parse the code up to each line, to see
# whether it forms whole commands.
bash_starts <- function(n, file, path) {
  res <- tryCatch(
    processx::run(
      shell_path("bash", path),
      c(shell_args("bash"), system.file("split.bash", package = "conch"), file),
      env = shell_env("bash"), error_on_status = FALSE, timeout = 60
    ),
    error = function(e) NULL
  )
  if (!is.null(res) && res$status == 0) read_bash_starts(res$stdout)
}

read_bash_starts <- function(x) {
  out <- strsplit(x, "\n", fixed = TRUE)[[1]]
  starts <- suppressWarnings(as.integer(out))
  if (!identical(starts[1], 1L)) return()
  list(starts = starts[!is.na(starts)], complete = "complete" %in% out)
}
