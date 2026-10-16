skip_if_no_shell <- function(shell) {
  skip_if(!nzchar(Sys.which(shell)), paste(shell, "is not installed"))
}

skip_if_no_zsh <- function() skip_if_no_shell("zsh")

# Start the test with no live sessions, and leave none behind.
local_fresh_sessions <- function(shell = "zsh", env = parent.frame()) {
  skip_if_no_shell(shell)
  restart_all <- function() {
    zsh_restart(NULL)
    bash_restart(NULL)
  }
  restart_all()
  withr::defer(restart_all(), envir = env)
}

# Knit R Markdown text in a scratch directory; return the markdown.
knit_text <- function(text, dir = withr::local_tempdir()) {
  withr::local_dir(dir)
  knitr::knit(text = text, quiet = TRUE, envir = new.env())
}
