local_m2 <- function(env = parent.frame()) local_fresh_sessions("macaulay2", env)

test_that("m2 is another name for the macaulay2 engine", {
  expect_identical(knitr::cache_engines$get("m2"), cache_macaulay2)
  skip_on_covr() # (it puts counters in the functions)
  expect_identical(body(knitr::knit_engines$get("m2")), body(eng_macaulay2))
})

test_that("definitions carry over between calls, and so do the output numbers", {
  local_m2()
  macaulay2_run("f = x -> x^2;")
  expect_equal(macaulay2_run("f 3", intern = TRUE), "o2 = 9")
  expect_equal(macaulay2_run(c("o2 + 1", "oo"), intern = TRUE), c("o3 = 10", "o4 = 10"))
})

test_that("results print as at M2's prompt; a trailing ; hides the value", {
  local_m2()
  out <- macaulay2_run(c("R = QQ[x, y]", "I = ideal(x^2, x*y);", "x^2"), intern = TRUE)
  expect_equal(out, c(
    "o1 = R", "", "o1 : PolynomialRing",
    "o2 : Ideal of R",
    "      2", "o3 = x", "", "o3 : R"
  ))
})

test_that("M2 decides where statements end; blank lines and comments print nothing", {
  local_m2()
  out <- macaulay2_run(c("f = (a,", "  b) -> a + b;", "", "-- a comment", "f(2, 3)", ""), intern = TRUE)
  expect_equal(out, "o2 = 5")
  res <- run_m2(c("a = 1", "", "f = (b,", "  c) -> b", "f(a, 2)"))
  expect_equal(res$starts, c(1L, 2L, 5L))
  expect_equal(res$units, c("o3 = 1\n", "o4 = f\n\no4 : FunctionClosure\n", "o5 = 1\n"))
})

test_that("form gives the value alone: in 2D, on one line or as TeX", {
  local_m2()
  macaulay2_run("R = QQ[x, y];")
  expect_equal(macaulay2_run("x^2 + 1", form = "net", intern = TRUE), c(" 2", "x  + 1"))
  expect_equal(macaulay2_run("x^2 + 1", form = "string", intern = TRUE), "x^2+1")
  expect_equal(macaulay2_run("x^2 + 1", form = "tex", intern = TRUE), "x^{2}+1")
  # (toString shows a resolution as Complex{...5...}, so that shows in 2D)
  out <- macaulay2_run("res coker vars R", form = "string", intern = TRUE)
  expect_match(out, "<--", all = FALSE)
  withr::local_options(conch.macaulay2.form = "string")
  expect_equal(macaulay2_run("matrix{{x, 1}}", intern = TRUE), "matrix {{x, 1}}")
  # the next run is back to M2's own way
  expect_equal(macaulay2_run("1", form = "standard", intern = TRUE), "o7 = 1")
  expect_error(macaulay2_run("1", form = "2d"), '"standard", "net", "string" or "tex"')
})

test_that("an error stops the run, with M2's message naming stdio and the chunk's line", {
  local_m2()
  out <- macaulay2_run(c("a = 1", '(print "hi"; 1/0)', "b = 2"), intern = TRUE)
  expect_equal(attr(out, "status"), 1L)
  expect_length(out, 3)
  expect_equal(out[1:2], c("o1 = 1", "hi"))
  expect_match(out[3], "^stdio:2:[0-9]+:.*error: division by zero$")
  # the session goes on, without b; the statement that failed kept its number
  expect_equal(macaulay2_run("(a, b)", intern = TRUE)[1], "o3 = (1, b)")
  expect_output(status <- macaulay2_run("1/0"), "error: division by zero")
  expect_equal(status, 1L)
})

test_that("an error in a function doesn't wait in M2's debugger", {
  local_m2()
  out <- macaulay2_run(c("h = x -> 1/x;", "h 0"), intern = TRUE, timeout = 30)
  expect_equal(attr(out, "status"), 1L)
  expect_match(out[1], "^stdio:1:[0-9]+:.*error: division by zero$")
  # (the backtrace goes as far as the code, not into conch's own lines)
  expect_true(all(grepl("^stdio:[12]:", out)))
})

test_that("a syntax error or unfinished code stops the run without hanging", {
  local_m2()
  out <- macaulay2_run(c("y = )", "z = 1"), intern = TRUE, timeout = 30)
  expect_equal(attr(out, "status"), 1L)
  expect_match(out, "^stdio:1:[0-9]+:.*error: syntax error", all = FALSE)
  # (M2 reads on to the end of the file, but conch takes that echo out too)
  expect_no_match(out, "z = 1", fixed = TRUE)
  expect_equal(attr(macaulay2_run("g = (1,", intern = TRUE, timeout = 30), "status"), 1L)
  expect_equal(macaulay2_run("z", intern = TRUE)[1], "o3 = z")
})

test_that("exit or restart ends the session with a clear error; the next call starts fresh", {
  local_m2()
  macaulay2_run("a = 5;")
  expect_error(macaulay2_run("exit 0"), "the macaulay2 session ended")
  expect_equal(macaulay2_run("a", intern = TRUE)[1], "o1 = a")
  macaulay2_run("a = 5;")
  # (restart starts M2 over in the same process, which conch mustn't wait on)
  expect_error(macaulay2_run("restart", timeout = 30), "ended \\(`exit`, `quit` or `restart`\\)")
  expect_equal(macaulay2_run("a", intern = TRUE)[1], "o1 = a")
})

test_that("a timeout kills the session", {
  local_m2()
  expect_error(macaulay2_run("while true do null", timeout = 2), "didn't finish within 2 seconds")
  expect_equal(macaulay2_run("1 + 1", intern = TRUE), "o1 = 2")
})

test_that("sessions are independent", {
  local_m2()
  macaulay2_run("a = 1;", session = "one")
  macaulay2_run("a = 2;", session = "two")
  expect_equal(macaulay2_run("a", session = "one", intern = TRUE), "o2 = 1")
  expect_equal(macaulay2_run("a", session = "two", intern = TRUE), "o2 = 2")
})

test_that("clearAll, and files the code loads itself, leave conch working", {
  local_m2()
  f <- withr::local_tempfile(fileext = ".m2", lines = c("t = 3", "t + 1"))
  # (on Windows, M2 runs in WSL, which has its own name for the file)
  m2 <- shell_path("macaulay2")
  if (in_wsl(m2)) f <- wsl_path(f, m2)
  out <- macaulay2_run(c("clearAll", sprintf('load "%s"', f), "t"), intern = TRUE)
  expect_equal(out, "o3 = 3")
  # a file the code inputs shows as M2 shows it, with i and o prompts
  out <- macaulay2_run(sprintf('input "%s"', f), intern = TRUE)
  expect_match(out, "^i+[0-9]+ : t \\+ 1$", all = FALSE)
  out <- macaulay2_run("t", intern = TRUE)
  expect_match(out, "^o[0-9]+ = 3$")
})

test_that("printWidth follows R's width option", {
  local_m2()
  withr::local_options(width = 40)
  out <- macaulay2_run("toList(1..30)", intern = TRUE)
  expect_true(all(nchar(out) <= 40))
  expect_gt(length(out), 1)
})

test_that("an install directory names the M2 inside it", {
  dir <- withr::local_tempdir()
  m2 <- file.path(dir, "Macaulay2-1.21", "bin", "M2")
  dir.create(dirname(m2), recursive = TRUE)
  file.create(m2)
  expect_equal(m2_in(file.path(dir, "Macaulay2-1.21")), m2)
  expect_equal(m2_in(m2), m2)
  expect_equal(m2_in(file.path(dir, "nowhere")), "")
  dir.create(file.path(dir, "Macaulay2-1.9"))
  dir.create(file.path(dir, "Macaulay2-1.25.11"))
  dir.create(file.path(dir, "Safari.app"))
  expect_equal(basename(mac_m2s(dir)), c("Macaulay2-1.25.11", "Macaulay2-1.21", "Macaulay2-1.9"))
  withr::local_options(conch.macaulay2 = file.path(dir, "Macaulay2-1.21"))
  expect_equal(shell_path("macaulay2"), m2)
})

test_that("macaulay2 chunks share one session, with output after each statement", {
  local_m2()
  md <- knit_text(c(
    "```{macaulay2}", "R = QQ[x, y]", "f = (a,", "  b) -> a + b;", "f(1, 2)", "```",
    "", "```{m2}", "f(o3, 1)", "```"
  ))
  expect_match(md, paste0(
    "``` macaulay2\nR = QQ[x, y]\n```\n\n```\n-- o1 = R\n-- \n-- o1 : PolynomialRing\n```\n\n",
    "``` macaulay2\nf = (a,\n  b) -> a + b;\nf(1, 2)\n```\n\n```\n-- o3 = 3\n```"
  ), fixed = TRUE)
  expect_match(md, "``` m2\nf(o3, 1)\n```\n\n```\n-- o4 = 4\n```", fixed = TRUE)
})

test_that("without a comment prefix, output is bare; form tex is display math", {
  local_m2()
  md <- knit_text(c(
    "```{macaulay2, comment = ''}", "R = QQ[x]", "```",
    "", "```{macaulay2, form = 'tex'}", "x^2", "```"
  ))
  expect_match(md, "```\no1 = R\n\no1 : PolynomialRing\n```", fixed = TRUE)
  expect_match(md, "$$\nx^{2}\n$$", fixed = TRUE)
})

test_that("results = 'hold' and echo = FALSE put the output in one piece", {
  local_m2()
  md <- knit_text(c("```{macaulay2, results = 'hold'}", "a = 1", "b = 2", "```"))
  expect_match(md, "``` macaulay2\na = 1\nb = 2\n```\n\n```\n-- o1 = 1\n-- o2 = 2\n```", fixed = TRUE)
  md <- knit_text(c("```{macaulay2, echo = FALSE}", "c = 3", "d = 4", "```"))
  expect_match(md, "```\n-- o3 = 3\n-- o4 = 4\n```", fixed = TRUE)
})

test_that("an error stops the render unless error = TRUE, which shows the code after it unrun", {
  local_m2()
  expect_error(
    knit_text(c("```{macaulay2, error = FALSE}", "1/0", "```")),
    "macaulay2 stopped at an error:\nstdio:1:"
  )
  md <- knit_text(c("```{macaulay2, error = TRUE}", "a = 1", "1/0", "b = 2", "```"))
  expect_match(md, paste0(
    "``` macaulay2\na = 1\n```\n\n```\n-- o2 = 1\n```\n\n",
    "``` macaulay2\n1/0\n```\n\n```\n-- stdio:2:[^\n]*error: division by zero\n```\n\n",
    "``` macaulay2\nb = 2\n```"
  ))
})

test_that("a cached macaulay2 chunk still sets up the session for later chunks", {
  local_m2()
  dir <- withr::local_tempdir()
  doc <- r"---(
```{macaulay2, cache=TRUE}
cached = "yes";
processID()
```

```{macaulay2}
cached
```
)---"
  first <- knit_text(doc, dir)
  macaulay2_restart(NULL) # as if this were a new render
  second <- knit_text(doc, dir)
  pid_line <- regmatches(first, regexpr("-- o2 = [0-9]+", first))
  expect_match(second, pid_line, fixed = TRUE)
  expect_match(second, "-- o3 = yes", fixed = TRUE)
})
