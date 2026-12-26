# RStudio runs one chunk by calling its engine itself. These do what its code does then
# (.rs.runUserDefinedEngine() and runUserDefinedEngine(), in NotebookAlternateEngines): the
# options that it passes, and what it makes of the value that comes back.

run_in_rstudio <- function(engine, code, ..., flags = list(rstudio.notebook.executing = TRUE)) {
  withr::local_options(flags)
  options <- list(engine = engine, label = "unnamed-chunk-1", dev = "png", error = FALSE)
  options <- knitr::opts_chunk$merge(utils::modifyList(options, list(...)))
  options$code <- code
  options$echo <- options$message <- FALSE
  knitr::knit_engines$get(engine)(options)
}

# What shows below the chunk. A condition shows only if `warning` isn't FALSE.
shown <- function(out) {
  expect_type(out, "list")
  vapply(out, FUN.VALUE = "", function(x) {
    if (inherits(x, "condition")) return(conditionMessage(x))
    expect_type(x, "character")
    expect_length(x, 1)
    if (inherits(x, "knit_image_paths")) paste0("<", tools::file_ext(x), ">") else x
  })
}

test_that("a render that a chunk in RStudio starts is still a render", {
  local_fresh_sessions("bash")
  chunk <- "```{bash}\necho hi\n```"
  plain <- knit_text(chunk)
  withr::local_options(rstudio.notebook.executing = TRUE)
  expect_true(in_rstudio_chunk())
  expect_equal(knit_text(chunk), plain)
  expect_match(plain, "## hi")
})

for (shell in c("zsh", "bash")) local({
  shell <- shell

  test_that(paste("RStudio gets a", shell, "chunk's output as one plain string"), {
    local_fresh_sessions(shell)
    expect_equal(shown(run_in_rstudio(shell, c("x=5", "echo one", "echo $x"))), "one\n5\n")
    # the session goes on, and a chunk that prints nothing shows nothing
    expect_equal(shown(run_in_rstudio(shell, "echo $x")), "5\n")
    expect_equal(run_in_rstudio(shell, "y=1"), list())
    expect_equal(run_in_rstudio(shell, "echo $x", results = "hide"), list())
    expect_match(shown(run_in_rstudio(shell, "x=6", eval = FALSE)), "doesn't run")
    expect_equal(shown(run_in_rstudio(shell, "echo $x")), "5\n")
  })

  test_that(paste("an error in a", shell, "chunk shows after the output in RStudio"), {
    local_fresh_sessions(shell)
    out <- run_in_rstudio(shell, c("echo before", "(exit 3)"))
    expect_equal(shown(out), c("before\n", paste0("Error: ", shell, " exited with status 3\n")))
    expect_s3_class(out[[2]], "error")
    expect_equal(shown(run_in_rstudio(shell, c("echo before", "(exit 3)"), error = TRUE)), "before\n")
    out <- shown(run_in_rstudio(shell, c("echo before", "exit 3")))
    expect_equal(out[1], "before\n")
    expect_match(out[2], "^Error: the .* session ended with exit status 3")
    # RStudio wouldn't show the condition here, so this is a real error, with all of its message
    long <- c("printf '%s\\n' {1..1000}", "false")
    for (hide in list(list(include = FALSE), list(warning = FALSE))) {
      e <- tryCatch(do.call(run_in_rstudio, c(list(shell, long), hide)), error = identity)
      expect_match(conditionMessage(e), "exited with status 1:\n1\n2\n.*\n1000\n$")
      expect_null(conditionCall(e))
    }
  })

  test_that(paste("RStudio gets the colors of a", shell, "chunk as escape codes"), {
    local_fresh_sessions(shell)
    code <- "printf '\\033]0;title\\007\\033[31mred\\033[0m\\033[K\\n'"
    expect_equal(shown(run_in_rstudio(shell, code)), "\033[31mred\033[0m\n")
    expect_equal(shown(run_in_rstudio(shell, "echo $CLICOLOR_FORCE", colors = TRUE)), "1\n")
    expect_error(run_in_rstudio(shell, c(code, "false"), include = FALSE), "status 1:\nred\n$")
  })
})

test_that("macaulay2 and lean chunks show their output in RStudio, without comment signs", {
  local_fresh_sessions("macaulay2")
  expect_equal(shown(run_in_rstudio("m2", c("a = 2", "a + 1"))), "o1 = 2\no2 = 3\n")
  expect_equal(shown(run_in_rstudio("macaulay2", "a^2", form = "tex")), "$$\n4\n$$\n")
  out <- shown(run_in_rstudio("macaulay2", c("a", "1/0")))
  expect_match(out[1], "^o4 = 2\n.*division by zero\n$")
  expect_equal(out[2], "Error: macaulay2 stopped at an error\n")
  local_fresh_sessions("lean")
  withr::local_options(conch.lean.project = FALSE)
  expect_equal(shown(run_in_rstudio("lean4", c("def a := 2", "#eval a"))), "2\n")
})

# A stand-in for matlab that prints text, a figure and more text for every run. It keeps the
# commands it gets.
fake_figure <- r"---(#!/bin/sh
printf 'banner\n\n%s:ready\n' "$CONCH_TOKEN"
while read -r line; do
  echo "$line" >>"$0.log"
  tok=$(printf '%s\n' "$line" | sed -n "s/.*conch_run('[^']*', '\([^']*\)'.*/\1/p")
  dir=$(printf '%s\n' "$line" | sed -n "s/.*conch_run('[^']*', '[^']*', '\([^']*\)'.*/\1/p")
  echo picture >"$dir/1.png"
  printf '>> \n%s:starts:1,2\nbefore\n\n%s:fig:%s/1.png\n\n%s:1:0\nafter\n\n%s:2:%s\n\n%s:end:%s\n>> ' \
    "$tok" "$tok" "$dir" "$tok" "$tok" "$STATUS" "$tok" "$STATUS"
done
)---"

local_fake_figure <- function(status = 0, env = parent.frame()) {
  skip_on_os("windows") # which can't run a shell script as a program
  path <- withr::local_tempfile(.local_envir = env)
  writeLines(fake_figure, path)
  Sys.chmod(path, "755")
  withr::local_options(conch.matlab = path, .local_envir = env)
  withr::local_envvar(STATUS = status, .local_envir = env)
  withr::defer(matlab_restart("fake"), envir = env)
  function() readLines(paste0(path, ".log"))
}

test_that("a figure goes to RStudio in a file it may move, between the text around it", {
  local_fake_figure()
  withr::local_dir(withr::local_tempdir())
  out <- run_in_rstudio("matlab", c("disp before; plot(1)", "disp after"), session = "fake", dev = "svg")
  expect_equal(shown(out), c("before\n", "<png>", "after\n"))
  expect_equal(readLines(out[[2]]), "picture")
  expect_length(dir(), 0)
})

test_that("RStudio's chunks heed the options in MATLAB's own option lines", {
  log <- local_fake_figure(status = 1)
  code <- c("%| session: fake", "%| fig-width: 3", "%| echo: true", "", "plot(1)", "x")
  out <- shown(run_in_rstudio("matlab", code))
  expect_equal(out, c("before\n", "<png>", "after\n", "Error: matlab stopped at an error\n"))
  expect_length(shown(run_in_rstudio("matlab", c("%| error: true", code))), 3)
  expect_match(log()[1], "'png', 3, ", fixed = TRUE)
  expect_true(is_live("matlab", "fake"))
  expect_false(is_live("matlab", "default"))
})

test_that("a recording shows in RStudio as a GIF, or as a still", {
  local_fake_vhs()
  withr::local_dir(withr::local_tempdir())
  for (format in list(NULL, "mp4", "webm", "gif")) {
    out <- run_in_rstudio("vhs", "Type \"a\"", format = format)
    expect_equal(shown(out), "<gif>")
    expect_true(file.exists(out[[1]]))
  }
  expect_equal(shown(run_in_rstudio("vhs", "Type \"a\"", format = "png")), "<png>")
  expect_match(shown(run_in_rstudio("vhs", "Type \"a\"", eval = FALSE)), "doesn't run")
  expect_error(run_in_rstudio("vhs", "Type \"a\"", format = "avi"), "must be one of")
  expect_error(run_in_rstudio("vhs", "Bogus"), "^vhs can't read the tape")
  expect_match(shown(run_in_rstudio("vhs", "Bogus", error = TRUE)), "^Error: vhs can't read the tape")
  expect_length(dir(), 0)
})

test_that("a run that's interrupted leaves nothing for the next one", {
  skip_on_os("windows") # where a script can't interrupt another
  skip_on_cran()
  skip_if_no_installed_conch()
  file <- withr::local_tempfile(fileext = ".R", lines = c(
    "library(conch)",
    "x <- bash_run('a=1; echo ready; echo ready >&2', intern = TRUE)",
    "cat('ready\\n')",
    "tryCatch(bash_run('echo old; sleep 5; echo older'), interrupt = function(e) cat('interrupted\\n'))",
    "bash_run('echo new ${a:-gone}')"
  ))
  p <- processx::process$new(
    file.path(R.home("bin"), "Rscript"), file,
    stdout = "|", stderr = "2>&1", cleanup_tree = TRUE
  )
  withr::defer(p$kill_tree())
  out <- ""
  while (p$is_alive() && !grepl("ready", out)) {
    p$poll_io(1000)
    out <- paste0(out, p$read_output())
  }
  Sys.sleep(0.5)
  p$interrupt()
  p$wait(20000)
  out <- paste0(out, p$read_all_output())
  expect_match(out, "conch stopped the bash session")
  expect_match(out, "interrupted\nnew gone\n$")
})
