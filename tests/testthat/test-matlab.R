# The tests that need MATLAB share one session, which skip_if_no_matlab()
# starts, rather than start a fresh one each (MATLAB takes half a minute), so
# they use names of their own. The ones that end the session come last.
local_matlab <- function() skip_if_no_matlab()

# A stand-in for matlab: a shell script, used for session "fake".
local_fake_matlab <- function(script, env = parent.frame()) {
  skip_on_os("windows") # which can't run a shell script as a program
  dir <- withr::local_tempdir(.local_envir = env)
  path <- file.path(dir, "matlab")
  writeLines(script, path)
  Sys.chmod(path, "755")
  withr::local_options(conch.matlab = path, .local_envir = env)
  withr::defer(matlab_restart("fake"), envir = env)
  path
}

# A fake that answers every run as MATLAB would two statements, `x = 3` and
# `y = 4`, prompts and all.
fake_two_statements <- r"---(#!/bin/sh
printf 'banner\n\n%s:ready\n' "$CONCH_TOKEN"
while read -r line; do
  tok=$(printf '%s\n' "$line" | sed -n "s/.*conch_run('[^']*', '\([^']*\)'.*/\1/p")
  printf '>> \n%s:starts:1,2\n\nx =\n\n     3\n\n\n%s:1:0\n\ny =\n\n     4\n\n\n%s:2:0\n\n%s:end:0\n>> ' \
    "$tok" "$tok" "$tok" "$tok"
done
)---"

test_that("matlab_in() finds bin/matlab in an app or install folder", {
  dir <- withr::local_tempdir()
  app <- file.path(dir, "MATLAB_R2024a.app")
  dir.create(file.path(app, "bin"), recursive = TRUE)
  file.create(file.path(app, "bin", "matlab"))
  expect_equal(matlab_in(app), file.path(app, "bin", "matlab"))
  expect_equal(matlab_in(file.path(app, "bin", "matlab")), file.path(app, "bin", "matlab"))
  expect_equal(matlab_in(dir), "")
  expect_equal(matlab_in(file.path(dir, "nothing")), "")
})

test_that("Mac apps and Linux installs come newest release first", {
  dir <- withr::local_tempdir()
  for (d in c("MATLAB_R2023b.app", "MATLAB_R2024a.app", "MATLAB_R2022a.app", "Other.app")) {
    dir.create(file.path(dir, "apps", d), recursive = TRUE)
  }
  expect_equal(
    basename(mac_matlabs(file.path(dir, "apps"))),
    c("MATLAB_R2024a.app", "MATLAB_R2023b.app", "MATLAB_R2022a.app")
  )
  for (d in c("R2023b", "R2024a", "licenses")) dir.create(file.path(dir, "linux", d), recursive = TRUE)
  expect_equal(basename(unix_matlabs(file.path(dir, "linux"))), c("R2024a", "R2023b"))
})

test_that("MATLAB's terminal codes and conch's own frames come out", {
  top <- paste0(
    "[\bWarning: watch out]\b \n",
    "[\b> In conch_run>run_statements (line 70)\nIn conch_run (line 41)]\b \nafter\n"
  )
  expect_equal(matlab_tidy(top), "Warning: watch out\nafter\n")
  inner <- paste0(
    "[\bWarning: inside]\b \n",
    "[\b> In warner (line 2)\nIn helper (line 5)\nIn conch_run>run_statements (line 70)\n",
    "In conch_run (line 41)]\b \n"
  )
  expect_equal(matlab_tidy(inner), "Warning: inside\n> In warner (line 2)\nIn helper (line 5)\n")
  expect_equal(matlab_tidy("{\bboom\n}\b \n"), "boom\n\n")
  log <- "a\n2026-11-09 13:24:39.590 MATLAB[30445:53753506] _LSScheduleNotificationFunction() failed\nb\n"
  expect_equal(matlab_tidy(log), "a\nb\n")
})

test_that("a figure's last record stays; records of figures never saved go", {
  dir <- withr::local_tempdir()
  a <- file.path(dir, "figure-1.png")
  b <- file.path(dir, "figure-2.png")
  file.create(c(a, b))
  rec <- function(f) paste0("\nconchX:fig:", f, "\n")
  outs <- c(paste0("x\n", rec(a)), rec(a), paste0(rec(b), rec(file.path(dir, "gone.png"))))
  expect_equal(matlab_figures(outs, "conchX"), c("x\n", rec(a), rec(b)))
})

test_that("a piece of output loses the blank lines at its ends", {
  expect_equal(matlab_trim("\nx =\n\n     3\n\n"), "x =\n\n     3\n")
  expect_equal(matlab_trim(" \nf =\n \nq^2\n \n"), "f =\n \nq^2\n")
  expect_equal(matlab_trim("\n\n"), "")
  expect_equal(matlab_trim("abc"), "abc")
})

test_that("conch gives up at once when MATLAB asks for a sign-in", {
  local_fake_matlab(c(
    "#!/bin/sh",
    "echo 'Please enter your MathWorks Account email address and press Enter:' >&2",
    "read email"
  ))
  start <- Sys.time()
  expect_error(matlab_run("1", session = "fake"), "sign in to your MathWorks account")
  expect_lt(as.numeric(difftime(Sys.time(), start, units = "secs")), 10)
})

test_that("a MATLAB that exits as it starts is an error, with its output", {
  local_fake_matlab(c("#!/bin/sh", "echo 'License checkout failed.'", "exit 1"))
  expect_error(matlab_run("1", session = "fake"), "exited with status 1.*License checkout failed")
})

test_that("a run's output comes without MATLAB's prompts or blank lines at the ends", {
  local_fake_matlab(fake_two_statements)
  expected <- c("x =", "", "     3", "", "", "y =", "", "     4")
  expect_equal(matlab_run(c("x = 3", "y = 4"), session = "fake", intern = TRUE), expected)
  # (the first run's last prompt comes ahead of the second run's output)
  expect_equal(matlab_run(c("x = 3", "y = 4"), session = "fake", intern = TRUE), expected)
})

test_that("each statement's output follows its code, as % comments", {
  local_fake_matlab(fake_two_statements)
  out <- knit_text("```{matlab, session='fake'}\nx = 3\ny = 4\n```")
  expect_match(out, "``` matlab\nx = 3\n```\n\n```\n% x =\n% \n%      3\n```", fixed = TRUE)
  expect_match(out, "``` matlab\ny = 4\n```\n\n```\n% y =\n% \n%      4\n```", fixed = TRUE)
  out <- knit_text("```{matlab, session='fake', comment=''}\nx = 3\ny = 4\n```")
  expect_match(out, "```\nx =\n\n     3\n```", fixed = TRUE)
})

# The rest need MATLAB.

test_that("variables carry over between calls; a trailing ; hides a value", {
  local_matlab()
  matlab_run("carried = 3;")
  expect_equal(matlab_run("carried + 1", intern = TRUE), c("ans =", "", "     4"))
})

test_that("values print as at MATLAB's prompt, without blank lines at the ends", {
  local_matlab()
  out <- matlab_run(c("v = [1 2; 3 4]", "w = 5;", "disp('done')"), intern = TRUE)
  expect_equal(out, c("v =", "", "     1     2", "     3     4", "", "done"))
})

test_that("a chunk's functions can be called before their definition, and later", {
  local_matlab()
  out <- matlab_run(c("r = sq_t(3)", "function y = sq_t(x)", "  y = x.^2;", "end"), intern = TRUE)
  expect_equal(out, c("r =", "", "     9"))
  expect_equal(matlab_run("sq_t(4)", intern = TRUE), c("ans =", "", "    16"))
  matlab_run(c("function y = sq_t(x)", "  y = x.^3;", "end"))
  expect_equal(matlab_run("sq_t(2)", intern = TRUE), c("ans =", "", "     8"))
})

test_that("a chunk can define a class", {
  local_matlab()
  matlab_run(c(
    "classdef Counter_t < handle",
    "  properties",
    "    n = 0",
    "  end",
    "  methods",
    "    function bump(obj)",
    "      obj.n = obj.n + 1;",
    "    end",
    "  end",
    "end"
  ))
  out <- matlab_run(c("c = Counter_t();", "c.bump(); c.bump();", "c.n"), intern = TRUE)
  expect_equal(out, c("ans =", "", "     2"))
})

test_that("an error stops the code, and reads as at MATLAB's prompt", {
  local_matlab()
  out <- matlab_run(c("disp('before')", "undefined_thing + 1", "disp('after')"), intern = TRUE)
  expect_equal(attr(out, "status"), 1L)
  expect_equal(as.vector(out), c("before", "Error: Unrecognized function or variable 'undefined_thing'."))
  out <- matlab_run("error('boom %d', 3)", intern = TRUE)
  expect_equal(as.vector(out), "Error: boom 3")
  out <- matlab_run("[1 2] * [3 4]", intern = TRUE)
  expect_equal(out[1], "Error using *")
  expect_no_match(paste(out, collapse = "\n"), "conch_run|evalin")
})

test_that("an error in a chunk's function counts lines from the top of the chunk", {
  local_matlab()
  matlab_run(c(
    "x = 1;",
    "function checkpos_t(v)",
    "  if v < 0",
    "    error('v is %d', v);",
    "  end",
    "end"
  ))
  out <- matlab_run("checkpos_t(-2)", intern = TRUE)
  expect_equal(as.vector(out), c("Error using checkpos_t (line 4)", "v is -2"))
})

test_that("a syntax error anywhere means none of the code runs", {
  local_matlab()
  out <- matlab_run(c("disp('should not run')", "x = (1"), intern = TRUE)
  expect_equal(attr(out, "status"), 2L)
  expect_equal(out[1], "Error: Line: 2 Column: 5")
  expect_no_match(paste(out, collapse = "\n"), "should not run", fixed = TRUE)
  out <- matlab_run(c("for k = 1:2", "  disp(k)"), intern = TRUE)
  expect_equal(attr(out, "status"), 2L)
})

test_that("warnings show as at MATLAB's prompt", {
  local_matlab()
  expect_equal(matlab_run("warning('watch out')", intern = TRUE), "Warning: watch out")
  matlab_run(c("function warner_t()", "  warning('inside');", "end"))
  expect_equal(matlab_run("warner_t", intern = TRUE), c("Warning: inside", "> In warner_t (line 2)"))
})

test_that("output to stderr comes in order", {
  local_matlab()
  out <- matlab_run("disp('a'); fprintf(2, 'b\\n'); disp('c')", intern = TRUE)
  expect_equal(out, c("a", "b", "c"))
})

test_that("UTF-8 survives the round trip", {
  local_matlab()
  s <- "héllo, 世界"
  expect_equal(matlab_run(sprintf("disp('%s')", s), intern = TRUE), s)
})

test_that("clear all, close all and clc work as usual", {
  local_matlab()
  out <- matlab_run(c("gone_t = 1;", "clear all; close all; clc", "exist('gone_t')"), intern = TRUE)
  expect_equal(out, c("ans =", "", "     0"))
})

test_that("outside knitr, figures stay open, and print nothing", {
  local_matlab()
  expect_equal(matlab_run("plot(1:3)", intern = TRUE), character())
  out <- matlab_run("numel(findobj(groot, 'Type', 'figure'))", intern = TRUE)
  expect_equal(out, c("ans =", "", "     1"))
  matlab_run("close all")
})

test_that("matlab chunks share one session, with output after each statement", {
  local_matlab()
  out <- knit_text(r"---(
```{matlab}
a = 6 * 7
b = [1 2
     3 4];
c = a + 1
```

```{matlab}
c
```
)---")
  at <- function(s) regexpr(s, out, fixed = TRUE)
  expect_true(all(diff(c(
    at("a = 6 * 7"), at("%     42"), at("b = [1 2"), at("c = a + 1"), at("%     43")
  )) > 0))
  expect_length(gregexpr("%     43", out, fixed = TRUE)[[1]], 2)
})

test_that("results = 'hold' puts all the output after all the code", {
  local_matlab()
  out <- knit_text("```{matlab, results='hold', comment=''}\nx = 1\ny = 2\n```")
  expect_match(out, "x = 1\ny = 2\n```\n\n```\nx =\n\n     1\n", fixed = TRUE)
})

test_that("an error stops the render unless error = TRUE", {
  local_matlab()
  expect_error(knit_text("```{matlab, error=FALSE}\nerror('boom')\n```"), "stopped at an error")
  out <- knit_text("```{matlab, error=TRUE}\nx = 1\nerror('boom')\ny = 2\n```")
  at <- function(s) regexpr(s, out, fixed = TRUE)
  expect_true(at("%      1") < at("error('boom')"))
  expect_true(at("error('boom')") < at("Error: boom"))
  expect_no_match(out, "%      2", fixed = TRUE)
})

test_that("a figure is fig.width by fig.height inches at dpi", {
  local_matlab()
  skip_if_not_installed("png")
  dir <- withr::local_tempdir()
  out <- knit_text("```{matlab, fig.width=4, fig.height=3, dpi=144}\nplot(1:10)\n```", dir)
  fig <- regmatches(out, regexpr("figure/[^)\"]+[.]png", out))
  expect_length(fig, 1)
  expect_equal(dim(png::readPNG(file.path(dir, fig)))[1:2], c(3 * 144, 4 * 144))
  out <- matlab_run("numel(findobj(groot, 'Type', 'figure'))", intern = TRUE)
  expect_equal(out[3], "     0")
})

test_that("each figure shows after the last statement it was current for", {
  local_matlab()
  dir <- withr::local_tempdir()
  out <- knit_text(r"---(
```{matlab}
x = linspace(0, 2*pi);
plot(x, sin(x))
title('Sine')
figure
plot(x, cos(x))
m = 1
```
)---", dir)
  figs <- gregexpr("figure/[^)\"]+[.]png", out)[[1]]
  expect_length(figs, 2)
  at <- function(s) regexpr(s, out, fixed = TRUE)
  expect_true(at("title('Sine')") < figs[1])
  expect_true(figs[1] < at("plot(x, cos(x))"))
  expect_true(at("%      1") < figs[2])
})

test_that("SVG and PDF figures are fig.width by fig.height inches", {
  local_matlab()
  dir <- withr::local_tempdir()
  out <- knit_text("```{matlab, fig.width=4, fig.height=3, dev='svg'}\nplot(1:10)\n```", dir)
  svg <- regmatches(out, regexpr("figure/[^)\"]+[.]svg", out))
  head <- paste(readLines(file.path(dir, svg), n = 20, warn = FALSE), collapse = " ")
  expect_match(head, '<svg[^>]* width="288(pt)?"')
  expect_match(head, '<svg[^>]* height="216(pt)?"')
  out <- knit_text("```{matlab, fig.width=4, fig.height=3, dev='pdf'}\nplot(1:10)\n```", dir)
  fig <- regmatches(out, regexpr("figure/[^)\"]+[.]pdf", out))
  bytes <- readBin(file.path(dir, fig), "raw", file.size(file.path(dir, fig)))
  pdf <- rawToChar(bytes[bytes != as.raw(0)])
  box <- regmatches(pdf, regexpr("/MediaBox *\\[[^]]*\\]", pdf, useBytes = TRUE))
  expect_equal(as.numeric(strsplit(trimws(gsub("[^0-9. ]", "", box)), " +")[[1]]), c(0, 0, 288, 216))
})

test_that("a figure made before an error still shows", {
  local_matlab()
  dir <- withr::local_tempdir()
  out <- knit_text("```{matlab, error=TRUE}\nplot(1:3)\nerror('boom')\n```", dir)
  expect_match(out, "Error: boom", fixed = TRUE)
  expect_match(out, "figure/[^)\"]+[.]png")
})

test_that("exit ends the session with a clear error; the next call starts fresh", {
  local_matlab()
  matlab_run("kept_t = 1;")
  expect_error(matlab_run("exit"), "matlab session ended with exit status 0")
  expect_equal(matlab_run("exist('kept_t')", intern = TRUE), c("ans =", "", "     0"))
})

test_that("a timeout kills the session", {
  local_matlab()
  expect_error(matlab_run("pause(20)", timeout = 5), "within 5 seconds")
})
