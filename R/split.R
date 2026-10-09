# Where each top-level command in `lines` starts, and whether the last one is
# complete. zsh's own parser decides, so heredocs, backslash continuations,
# if/for blocks, open quotes and trailing `&&` or `|` all count as one command.
#
# An interactive zsh prints its PS2 prompt before a line that continues a
# command and its PS1 prompt before a line that starts one. `-n` makes it
# parse without executing anything, and with prompt expansion off it prints
# its default prompts literally, as "%m%# " and "%_> ". (processx runs it
# detached from any terminal, so the prompts come back on stderr.)
command_starts <- function(lines, zsh = NULL) {
  lines <- as_lines(lines)
  n <- length(lines)
  file <- tempfile("conch-split", fileext = ".zsh")
  writeLines(enc2utf8(lines), file, useBytes = TRUE)
  on.exit(unlink(file), add = TRUE)
  res <- tryCatch(
    processx::run(zsh %||% getOption("conch.zsh", "zsh"), c(
      "-f", "-i", "-n", "-o", "interactive_comments",
      "+o", "bang_hist", "+o", "prompt_percent", "+o", "prompt_sp",
      "+o", "prompt_cr", "+o", "monitor", "+o", "zle"
    ), stdin = file, error_on_status = FALSE, timeout = 10),
    error = function(e) NULL
  )
  prompts <- if (!is.null(res)) {
    regmatches(res$stderr, gregexpr("%m%# |%_> ", res$stderr))[[1]]
  }
  # if zsh didn't answer for every line, run the code as one piece
  if (length(prompts) < n + 1) return(list(starts = 1L, complete = TRUE))
  new <- prompts[seq_len(n + 1)] == "%m%# "
  list(starts = unique(c(1L, which(new[seq_len(n)]))), complete = new[n + 1])
}
