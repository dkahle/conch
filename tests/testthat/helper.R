skip_if_no_zsh <- function() {
  skip_if(!nzchar(Sys.which("zsh")), "zsh is not installed")
}

# Start the test with no live sessions, and leave none behind.
local_fresh_sessions <- function(env = parent.frame()) {
  skip_if_no_zsh()
  zsh_restart(NULL)
  withr::defer(zsh_restart(NULL), envir = env)
}

# Knit R Markdown text in a scratch directory; return the markdown.
knit_text <- function(text, dir = withr::local_tempdir()) {
  withr::local_dir(dir)
  knitr::knit(text = text, quiet = TRUE, envir = new.env())
}
