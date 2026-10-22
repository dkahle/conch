skip_if_no_shell <- function(shell) {
  skip_if(!nzchar(Sys.which(shell)), paste(shell, "is not installed"))
}

skip_if_no_zsh <- function() skip_if_no_shell("zsh")

# netcat has to know -U, and a sandbox may not let it listen.
skip_if_no_netcat <- function() {
  skip_if_no_zsh()
  skip_if(!nzchar(Sys.which("nc")), "netcat is not installed")
  path <- tempfile(fileext = ".sock")
  on.exit(unlink(path))
  code <- paste(
    'nc -lU "$1" &',
    'for i in {1..20}; do [[ -S $1 ]] && break; sleep 0.1; done',
    '[[ -S $1 ]]; ok=$?; kill $! 2>/dev/null; exit $ok',
    sep = "\n"
  )
  status <- system2("zsh", c("-fc", shQuote(code), "_", shQuote(path)), stdout = FALSE, stderr = FALSE)
  skip_if(status != 0, "netcat can't listen on a Unix socket here")
}

# A kernel can be installed but unlicensed (or its license server out of
# reach), so check that it really evaluates something. Once per test run.
skip_if_no_wolfram <- function() {
  if (is.null(the_tests$wolfram)) {
    the_tests$wolfram <- tryCatch(
      {
        out <- mathematica_run("1 + 1", session = "conch-check", intern = TRUE, timeout = 60)
        identical(as.vector(out), "2")
      },
      error = function(e) FALSE
    )
    mathematica_restart("conch-check")
  }
  skip_if(!the_tests$wolfram, "no working Wolfram kernel")
}
the_tests <- new.env(parent = emptyenv())

# Likewise, check that M2 is there and really runs. Once per test run.
skip_if_no_m2 <- function() {
  if (is.null(the_tests$m2)) {
    the_tests$m2 <- tryCatch(
      {
        out <- macaulay2_run("1 + 1", session = "conch-check", intern = TRUE, timeout = 60)
        identical(as.vector(out), "o1 = 2")
      },
      error = function(e) FALSE
    )
    macaulay2_restart("conch-check")
  }
  skip_if(!the_tests$m2, "no working Macaulay2")
}

# Start the test with no live sessions, and leave none behind.
local_fresh_sessions <- function(shell = "zsh", env = parent.frame()) {
  switch(shell,
    mathematica = skip_if_no_wolfram(),
    macaulay2 = skip_if_no_m2(),
    skip_if_no_shell(shell)
  )
  restart_all <- function() {
    zsh_restart(NULL)
    bash_restart(NULL)
    mathematica_restart(NULL)
    macaulay2_restart(NULL)
  }
  restart_all()
  withr::defer(restart_all(), envir = env)
}

# Knit R Markdown text in a scratch directory; return the markdown.
knit_text <- function(text, dir = withr::local_tempdir()) {
  withr::local_dir(dir)
  knitr::knit(text = text, quiet = TRUE, envir = new.env())
}
