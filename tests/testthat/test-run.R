test_that("state carries over between calls", {
  local_fresh_sessions()
  zsh_run(c(
    "x=5",
    "f() { print -r -- \"f:$1\" }",
    "alias hi='print -r -- alias-ok'",
    "setopt extended_glob",
    "typeset -A h=(k v)",
    "cd /"
  ))
  expect_equal(
    zsh_run(c(
      "print $x", "f arg", "hi", "[[ -o extendedglob ]] && print opt-ok",
      "print $h[k]", "pwd"
    ), intern = TRUE),
    c("5", "f:arg", "alias-ok", "opt-ok", "v", "/")
  )
})

test_that("output comes back exactly, with the exit status", {
  local_fresh_sessions()
  expect_equal(conch:::run_code("print -n abc")$output, "abc")
  expect_equal(conch:::run_code("print abc")$output, "abc\n")
  expect_equal(zsh_run("print -l a '' b ''", intern = TRUE), c("a", "", "b", ""))
  out <- zsh_run("print partial; false", intern = TRUE)
  expect_equal(as.vector(out), "partial")
  expect_equal(attr(out, "status"), 1L)
  expect_output(status <- zsh_run("print hi"), "hi")
  expect_equal(status, 0L)
})

test_that("code can't read zsh's stdin, so it can't swallow later code", {
  local_fresh_sessions()
  expect_equal(zsh_run(c("cat", "print after"), intern = TRUE), "after")
})

test_that("a parse error doesn't end the session", {
  local_fresh_sessions()
  zsh_run("keep=1")
  out <- zsh_run('print "unterminated', intern = TRUE)
  expect_match(out, "unmatched")
  expect_gt(attr(out, "status"), 0)
  expect_equal(zsh_run("print $keep", intern = TRUE), "1")
})

test_that("messages name zsh, not conch's temp file", {
  local_fresh_sessions()
  out <- zsh_run("no_such_command_xyz", intern = TRUE)
  expect_equal(as.vector(out), "zsh:1: command not found: no_such_command_xyz")
  expect_equal(attr(out, "status"), 127L)
})

test_that("`exit` ends the session with a clear error; the next call starts fresh", {
  local_fresh_sessions()
  zsh_run("gone=1")
  expect_error(zsh_run("exit 3"), "exit status 3")
  expect_equal(zsh_run("print ${gone:-unset}", intern = TRUE), "unset")
})

test_that("a timeout kills the session and everything it started", {
  local_fresh_sessions()
  zsh_run("marker=1")
  # (via a variable, not the output: some sandboxes print a complaint about
  # renicing the job, at an unpredictable point)
  zsh_run("sleep 60 & bgpid=$!", intern = TRUE)
  bg <- as.integer(zsh_get("bgpid"))
  start <- Sys.time()
  expect_error(zsh_run("sleep 30", timeout = 1), "within 1 seconds")
  expect_lt(as.numeric(difftime(Sys.time(), start, units = "secs")), 10)
  expect_equal(zsh_run("print ${marker:-fresh}", intern = TRUE), "fresh")
  # the background sleep is gone too (allow a moment for it to be reaped)
  for (i in 1:20) if (!tools::pskill(bg, 0L)) break else Sys.sleep(0.1)
  expect_false(tools::pskill(bg, 0L))
})

test_that("sessions are independent", {
  local_fresh_sessions()
  zsh_run("v=a", session = "one")
  expect_equal(zsh_run("print ${v:-unset}", session = "two", intern = TRUE), "unset")
  expect_equal(zsh_run("print ${v:-unset}", session = "one", intern = TRUE), "a")
})

test_that("`set -x` shows the code's own commands but not conch's", {
  local_fresh_sessions()
  zsh_run("set -x")
  expect_equal(zsh_run("print hi", intern = TRUE), c("+zsh:1> print hi", "hi"))
  expect_equal(zsh_run("print -n no-newline", intern = TRUE), c("+zsh:1> print -n no-newline", "no-newline"))
})

test_that("`set -v` doesn't echo conch's command line", {
  local_fresh_sessions()
  zsh_run("set -v")
  expect_equal(zsh_run("print hi", intern = TRUE), c("print hi", "hi"))
})

test_that("code that redirects stdout can't hang the session", {
  local_fresh_sessions()
  zsh_run("exec {saved}>&1 >/dev/null")
  expect_equal(zsh_run("print hidden", intern = TRUE), character())
  zsh_run("exec >&$saved")
  expect_equal(zsh_run("print back", intern = TRUE), "back")
})

test_that("UTF-8 survives the round trip", {
  local_fresh_sessions()
  expect_equal(
    zsh_run("print -r -- 'héllo ✓'", intern = TRUE),
    "héllo ✓"
  )
})

test_that("conch leaves R's random numbers alone", {
  local_fresh_sessions()
  set.seed(1)
  a <- runif(1)
  set.seed(1)
  zsh_run("true")
  b <- runif(1)
  expect_identical(a, b)
})

test_that("text of more than a million characters isn't cut short", {
  expect_equal(nchar(substring(strrep("y", 1.5e6), 11)), 1.5e6 - 10)
})

test_that("megabytes of output don't get in the way of an error, or take long", {
  local_fresh_sessions("bash")
  flood <- "head -c 40000000 /dev/zero | tr '\\0' y"
  expect_error(bash_run(paste0(flood, "; sleep 60"), timeout = 5), "bash didn't finish within 5 seconds.*:\nyyyy")
  time <- system.time(out <- bash_run(c(flood, "nope_xyz"), intern = TRUE))[["elapsed"]]
  expect_equal(nchar(out), nchar("bash: line 2: nope_xyz: command not found") + 4e7)
  expect_match(substring(out, 4e7 + 1, nchar(out)), "bash: line 2: nope_xyz: command not found", fixed = TRUE)
  expect_lt(time, 30)
})
