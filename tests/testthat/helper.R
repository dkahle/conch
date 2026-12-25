skip_if_no_shell <- function(shell) {
  # (on Windows, conch looks beyond the PATH, whose bash may be WSL's, which it
  # can't use)
  found <- if (is_windows()) {
    tryCatch(nzchar(shell_path(shell)), error = function(e) FALSE)
  } else {
    nzchar(Sys.which(shell))
  }
  skip_if(!found, paste(shell, "is not installed"))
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

# Quarto starts its own R, which has to find an installed copy of conch.
skip_if_no_quarto <- function() {
  skip_on_cran()
  skip_if(!nzchar(Sys.which("quarto")), "Quarto is not installed")
  skip_if_not_installed("rmarkdown") # Quarto's knitr engine needs it
  skip_if_no_installed_conch()
}

skip_if_no_installed_conch <- function() {
  found <- suppressWarnings(system2(
    file.path(R.home("bin"), "Rscript"),
    c("-e", shQuote("cat(requireNamespace('conch', quietly = TRUE))")),
    stdout = TRUE, stderr = FALSE
  ))
  skip_if(!identical(found, "TRUE"), "conch isn't installed where a new R can find it")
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

# Likewise for MATLAB, which may also want a sign-in. Once per test run.
# MATLAB takes half a minute to start, so the session this starts stays up,
# and the MATLAB tests share it. The skip says what went wrong ("" when
# nothing did), since an installed MATLAB that won't start needs fixing.
skip_if_no_matlab <- function() {
  if (is.null(the_tests$matlab)) {
    the_tests$matlab <- tryCatch(
      {
        # (not disp(), which pads a number to the width of a column)
        out <- matlab_run("fprintf('%d\\n', 1 + 1)", intern = TRUE, timeout = 600)
        if (identical(as.vector(out), "2")) "" else paste0("it printed:\n", paste(out, collapse = "\n"))
      },
      error = function(e) conditionMessage(e)
    )
  }
  skip_if(nzchar(the_tests$matlab), paste("no working MATLAB:", substr(the_tests$matlab, 1, 1000)))
}

# Likewise for Lean, outside any Lake project. Once per test run.
skip_if_no_lean <- function() {
  if (is.null(the_tests$lean)) {
    the_tests$lean <- tryCatch(
      {
        withr::local_options(conch.lean.project = FALSE)
        out <- lean_run("#eval 1 + 1", session = "conch-check", intern = TRUE, timeout = 300)
        identical(as.vector(out), "2")
      },
      error = function(e) FALSE
    )
    lean_restart("conch-check")
  }
  skip_if(!the_tests$lean, "no working Lean")
}

# Start the test with no live sessions, and leave none behind.
local_fresh_sessions <- function(shell = "zsh", env = parent.frame()) {
  switch(shell,
    mathematica = skip_if_no_wolfram(),
    macaulay2 = skip_if_no_m2(),
    lean = skip_if_no_lean(),
    skip_if_no_shell(shell)
  )
  restart_all <- function() {
    zsh_restart(NULL)
    bash_restart(NULL)
    mathematica_restart(NULL)
    macaulay2_restart(NULL)
    matlab_restart(NULL)
    lean_restart(NULL)
  }
  restart_all()
  withr::defer(restart_all(), envir = env)
}

# Knit R Markdown text in a scratch directory; return the markdown.
knit_text <- function(text, dir = withr::local_tempdir()) {
  withr::local_dir(dir)
  knitr::knit(text = text, quiet = TRUE, envir = new.env())
}
