# Octave starts in about half a second, so most tests have a session of their
# own.

test_that("octave_in() finds the program in an install folder", {
  dir <- withr::local_tempdir()
  dir.create(file.path(dir, "mac", "bin"), recursive = TRUE)
  dir.create(file.path(dir, "GNU Octave", "Octave-9.2.0", "mingw64", "bin"), recursive = TRUE)
  dir.create(file.path(dir, "GNU Octave", "Octave-10.1.0"))
  program <- file.path(dir, "mac", "bin", "octave")
  exe <- file.path(dir, "GNU Octave", "Octave-9.2.0", "mingw64", "bin", "octave-cli.exe")
  file.create(program, exe)
  expect_equal(octave_in(file.path(dir, "mac")), program)
  expect_equal(octave_in(program), program)
  expect_equal(octave_in(file.path(dir, "GNU Octave", "Octave-9.2.0")), exe)
  expect_equal(octave_in(dir), "")
  expect_equal(octave_in(file.path(dir, "nothing")), "")
  expect_equal(
    basename(windows_octaves(file.path(dir, "GNU Octave"))),
    c("Octave-10.1.0", "Octave-9.2.0")
  )
  expect_length(windows_octaves(file.path(dir, "nothing")), 0)
})

test_that("conch's own frames come out of a warning's trace", {
  ours <- "    conch_run>run_unit at line 95 column 3\n    conch_run at line 37 column 6\n\n"
  expect_equal(
    octave_tidy(paste0("warning: w\nwarning: called from\n    f at line 2 column 3\n", ours, "a\n")),
    "warning: w\nwarning: called from\n    f at line 2 column 3\n\na\n"
  )
  expect_equal(
    octave_tidy(paste0("warning: w\nwarning: called from\n", ours, "a\n")), "warning: w\na\n"
  )
})

test_that("what macOS says as it draws stays out of the output", {
  said <- "FALLBACK (log once): Fallback to SW vertex processing, m_disable_code: 2000\n"
  expect_equal(octave_tidy(paste0("\n", said, said, "a\n")), "\na\n")
  expect_equal(octave_tidy(paste0("no newline", said)), "no newline")
  expect_equal(octave_tidy(c("a\n", trimws(said), "FALLBACK = 1\n")), c("a\n", "", "FALLBACK = 1\n"))
})

# The lines where conch splits the code, if all of it runs.
starts <- function(code) {
  res <- run_matlab(code, shell = "octave")
  expect_equal(res$status, 0, info = res$output)
  res$starts
}

test_that("variables and functions carry over; values print as at the prompt", {
  local_fresh_sessions("octave")
  expect_output(octave_run(c("x = 3;", "function y = sq(x), y = x.^2; end")), NA)
  expect_equal(octave_run("sq(x)", intern = TRUE), "ans = 9")
  expect_equal(octave_run("ans + 1", intern = TRUE), "ans = 10")
  expect_equal(octave_run("y = 1:3", intern = TRUE), c("y =", "", "   1   2   3"))
  octave_run("format long")
  expect_equal(octave_run("pi", intern = TRUE), "ans = 3.141592653589793")
  expect_equal(octave_run("x = 1", session = "other", intern = TRUE), "x = 1")
  expect_equal(octave_run("x", intern = TRUE), "x = 3")
  octave_restart()
  expect_match(octave_run("x", intern = TRUE), "'x' undefined", all = FALSE)
})

test_that("statements that span lines stay whole, in Octave's own syntax too", {
  local_fresh_sessions("octave")
  expect_equal(starts(c(
    "%{",                               # 1
    "  end, x = (",
    "%}",
    "x = 1; # Octave's comment",
    "",
    "% a comment that says `for`",
    "x += 1;",                          # 5
    "if x != 1, y = 2; endif, y++;",    # 8
    "do",                               # 9
    "  x--;",
    "until x < 0",
    "a = [1 2 3]'; b = a';",            # 12
    "s = 'it''s %{ not a comment';",    # 13
    "c = {1, ... a comment",            # 14
    "     'two'};",
    "m = [1, 2 % a comment ]",          # 16
    "     3, 4 # and another [",
    "    ]';",
    "unwind_protect",                   # 19
    "  z = 1;",
    "unwind_protect_cleanup",
    "  z = 2;",
    "end_unwind_protect",
    "hold = 3;",                        # 24
    "z = hold ...",                     # 25
    "  + 1;",
    "t = \"one\\",                      # 27
    "two\";",
    "switch z",                         # 29
    "  case {3, 4}",
    "    disp four",
    "end",
    "function noargs",                  # 33
    "  %{",
    "  end",
    "  %}",
    "  disp hello",
    "endfunction",
    "function r = one(), r = 1; end",   # 39
    "noargs",                           # 40
    "if one()",                         # 41
    "",
    "  while true, break; end",
    "end",
    "format long",                      # 45
    "%!test disp(1)"                    # 46
  )), c(1, 5, 8, 9, 12, 13, 14, 16, 19, 24, 25, 27, 29, 33, 39, 40, 41, 45, 46))
  expect_equal(octave_run("[x, y, z, hold], t, m", intern = TRUE), c(
    "ans =", "", "  -1   3   4   3", "", "t = onetwo", "m =", "", "   1   3", "   2   4"
  ))
})

test_that("code with nothing in it, or only comments, is one empty piece", {
  local_fresh_sessions("octave")
  for (code in list("", "% only", c("", "# two", ""))) expect_equal(starts(code), 1)
  expect_equal(octave_run("% only", intern = TRUE), character())
})

test_that("code can call a function that's defined below it", {
  local_fresh_sessions("octave")
  code <- c(
    "f(1)", "function f(x), printf('%d one\\n', x), end",
    "f(2)", "function f(x)", " disp two", "end", "f(3)"
  )
  expect_equal(octave_run(code, intern = TRUE), c("1 one", "2 one", "two"))
  # (not if other code shares the function's line, which has to wait its turn)
  code <- c("x = 1", "function g(), end, x = 2", "x")
  expect_equal(octave_run(code, intern = TRUE), c("x = 1", "x = 2", "x = 2"))
  # one that has no end goes to the end of the code
  expect_equal(octave_run(c("function h()", "disp h"), intern = TRUE), character())
  expect_equal(octave_run("h", intern = TRUE), "h")
  # `clear all` takes functions away, as at the prompt
  out <- octave_run(c("clear all", "g2", "function g2", "disp g2", "end"), intern = TRUE)
  expect_equal(out[1], "error: 'g2' undefined near line 2, column 1")
})

test_that("errors and warnings count lines from the top of the code", {
  local_fresh_sessions("octave")
  code <- c(
    "% one", "", "function f(n)", "  if n > 1", "    warning('big');",
    "    error('too big: %d', n);", "  end", "end"
  )
  octave_run(code)
  out <- octave_run(c("", "f(1)", "f(2)", "disp never"), intern = TRUE)
  expect_equal(attr(out, "status"), 1)
  expect_equal(as.vector(out), c(
    "warning: big", "warning: called from", "    f at line 5 column 5", "",
    "error: too big: 2", "error: called from", "    f at line 6 column 5"
  ))
  out <- octave_run(c("x = 1;", "", "for i = 1:2", "  nothing_here(i)", "end"), intern = TRUE)
  expect_equal(as.vector(out), "error: 'nothing_here' undefined near line 4, column 3")
  expect_equal(octave_run("warning('top')", intern = TRUE), "warning: top")
  # (an error that comes without a stack)
  expect_match(octave_run("str2func(3)", intern = TRUE), "^error: str2func: .* must be a string$")
})

test_that("conch leaves lasterr, lastwarn and the warnings' states alone", {
  local_fresh_sessions("octave")
  code <- c("warning('off', 'My:own');", "warning('My:other', 'w');", "error('My:id', 'e');")
  octave_run(code, intern = TRUE)
  code <- c(
    "[~, e] = lasterr()", "function f, end", "", "[~, w] = lastwarn()", "warning('My:own', 'quiet')"
  )
  expect_equal(octave_run(code, intern = TRUE), c("e = My:id", "w = My:other"))
  # the parser's own warning comes once
  out <- octave_run(c("", "if (a = 1), end"), intern = TRUE)
  expect_length(grep("suggest parenthesis", out), 1)
})

test_that("a syntax error anywhere means that nothing runs", {
  local_fresh_sessions("octave")
  out <- octave_run(c("disp(1)", "", "y = 1)", "disp(2)"), intern = TRUE)
  expect_equal(attr(out, "status"), 2)
  expect_equal(as.vector(out), c(
    "error: syntax error near line 3, column 6", "", ">>> y = 1)", "         ^"
  ))
  out <- octave_run(c("disp(1)", "if true", "  disp(2)"), intern = TRUE)
  expect_equal(attr(out, "status"), 2)
  expect_match(out, "syntax error at the end of the code")
})

test_that("a chunk can define a class, once", {
  local_fresh_sessions("octave")
  counter <- function(by) c(
    "% counts", "classdef Counter < handle", "  properties", "    n = 0", "  end", "  methods",
    "    function bump(obj)", paste0("      obj.n = obj.n + ", by, ";"), "    end", "  end", "end"
  )
  expect_equal(octave_run(counter(1), intern = TRUE), character())
  expect_equal(octave_run(c("c = Counter();", "c.bump(); c.bump();", "c.n"), intern = TRUE), "ans = 2")
  # (as when a chunk runs again in RStudio)
  expect_equal(octave_run(counter(1), intern = TRUE), character())
  expect_equal(octave_run("c.bump(); c.n", intern = TRUE), "ans = 3")
  out <- octave_run(counter(5), intern = TRUE)
  expect_equal(attr(out, "status"), 2)
  expect_match(out[1], "has a class Counter already")
  octave_run("restoredefaultpath;")
  expect_equal(octave_run(c("d = Counter();", "d.n"), intern = TRUE), "ans = 0")
  out <- octave_run(c("classdef Bad", "  properties", "    x = (", "  end", "end"), intern = TRUE)
  expect_equal(attr(out, "status"), 2)
  expect_match(out[1], "error: .* near line 4")
})

test_that("return ends the code, and clear all does no harm", {
  local_fresh_sessions("octave")
  expect_equal(octave_run(c("disp(1)", "return", "disp(2)"), intern = TRUE), "1")
  code <- c("x = 1;", "clear all", "close all", "more on", "exist('x')")
  expect_equal(octave_run(code, intern = TRUE), "ans = 0")
  expect_equal(octave_run("disp(3)", intern = TRUE), "3")
})

test_that("code that asks for input fails at once", {
  local_fresh_sessions("octave")
  for (code in c("input('? ')", "keyboard", "pause")) {
    out <- octave_run(c("clear all", code, "disp never"), intern = TRUE, timeout = 20)
    name <- sub("\\(.*", "", code)
    expect_equal(as.vector(out), paste0("error: ", name, ": the code of a chunk can't read input"))
  }
  expect_equal(octave_run(c("pause(0.01)", "disp(1)"), intern = TRUE), "1")
})

test_that("output comes in order, whoever prints it, and UTF-8 and long output arrive whole", {
  local_fresh_sessions("octave")
  code <- "printf('a\\n'); fprintf(stderr, 'b\\n'); system('echo c; echo d >&2'); warning('e'); puts(\"f\\n\");"
  expect_equal(octave_run(code, intern = TRUE), c("a", "b", "c", "d", "warning: e", "f"))
  expect_equal(octave_run("disp('h\u00e9llo \u2713')", intern = TRUE), "h\u00e9llo \u2713")
  out <- octave_run("printf('%d\\n', 1:2e5)", intern = TRUE)
  expect_equal(out, as.character(1:2e5))
})

test_that("a session skips the user's .octaverc, and starts in R's working directory", {
  local_fresh_sessions("octave")
  home <- withr::local_tempdir()
  writeLines("from_octaverc = 1;", file.path(home, ".octaverc"))
  dir <- withr::local_tempdir()
  withr::local_envvar(HOME = home)
  withr::local_dir(dir)
  writeLines("from_octaverc = 1;", ".octaverc")
  out <- octave_run("exist('from_octaverc'), disp(pwd)", intern = TRUE)
  expect_equal(out, c("ans = 0", normalizePath(dir)))
})

test_that("exit and a timeout end the session with a clear error; the next call starts fresh", {
  local_fresh_sessions("octave")
  expect_error(octave_run(c("disp(1)", "exit(3)")), "ended with exit status 3 .*:\n1\n")
  expect_equal(octave_run("x = 1", intern = TRUE), "x = 1")
  expect_error(
    octave_run(c("disp(1)", "while true, end"), timeout = 1),
    "didn't finish within 1 seconds.*:\n1\n"
  )
  expect_match(octave_run("x", intern = TRUE), "undefined")
})

test_that("octave chunks share one session, with output after each statement", {
  local_octave()
  out <- knit_text(c(
    "```{octave}", "a = 1", "", "% twice", "b = [1 2", "     3 4]", "c = 5;", "```", "",
    "```{octave, comment=''}", "a + c", "```"
  ))
  expect_match(out, paste0(
    "``` octave\na = 1\n```\n\n```\n## a = 1\n```\n\n",
    "``` octave\n% twice\nb = [1 2\n     3 4]\n```\n\n```\n## b =\n## \n##    1   2\n##    3   4\n```\n\n",
    "``` octave\nc = 5;\n```\n"
  ), fixed = TRUE)
  expect_match(out, "\n```\nans = 6\n```", fixed = TRUE)
  out <- knit_text(c("```{octave, results='hold'}", "a = 1", "b = 2", "```"))
  expect_match(out, "``` octave\na = 1\nb = 2\n```\n\n```\n## a = 1\n## b = 2\n```", fixed = TRUE)
})

test_that("an error stops the render unless error = TRUE, and a cached chunk runs again", {
  local_octave()
  chunk <- function(error) c(paste0("```{octave, error=", error, "}"), "a = 1", "nope", "b = 2", "```")
  expect_error(knit_text(chunk(FALSE)), "octave stopped at an error:\na = 1\nerror: 'nope' undefined near line 2")
  out <- knit_text(chunk(TRUE))
  expect_match(out, paste0(
    "``` octave\nnope\n```\n\n```\n## error: 'nope' undefined near line 2, column 1\n```\n\n",
    "``` octave\nb = 2\n```"
  ), fixed = TRUE)
  dir <- withr::local_tempdir()
  cached <- c("```{octave, cache=TRUE}", "kept = 7;", "```", "", "```{octave}", "kept", "```")
  knit_text(cached, dir)
  octave_restart()
  octave_run("1;")
  expect_match(knit_text(cached, dir), "## kept = 7", fixed = TRUE)
})

test_that("matlab chunks can run in Octave", {
  local_octave()
  old <- knitr::knit_engines$get("matlab")
  withr::defer(knitr::knit_engines$set(matlab = old))
  knitr::knit_engines$set(matlab = eng_octave)
  out <- knit_text(c("```{matlab}", "%| echo: false", "x = 2", "```"))
  expect_match(out, "## x = 2", fixed = TRUE)
  expect_no_match(out, "``` matlab", fixed = TRUE)
  expect_equal(octave_run("x", intern = TRUE), "x = 2")
})

test_that("an octave chunk shows its output in RStudio", {
  local_fresh_sessions("octave")
  withr::local_options(rstudio.notebook.executing = TRUE)
  run <- function(code) {
    options <- knitr::opts_chunk$merge(list(engine = "octave", label = "a", error = FALSE, code = code))
    eng_octave(options)
  }
  expect_equal(run(c("#| results: markup", "x = 3", "y = 1:2")), list("x = 3\ny =\n\n   1   2\n"))
  out <- run(c("x", "nope"))
  expect_match(out[[1]], "^x = 3\nerror: 'nope' undefined")
  expect_equal(conditionMessage(out[[2]]), "Error: octave stopped at an error\n")
})

test_that("a vhs chunk says that it can't record Octave", {
  expect_error(shell_start("octave", "default", tempdir()), "can't record Octave sessions yet")
})

test_that("without a way to draw, the error says what's missing", {
  local_fresh_sessions("octave")
  tools <- octave_run("disp(numel(available_graphics_toolkits()))", intern = TRUE)
  skip_if(tools != "0", "Octave can draw here")
  expect_match(octave_run("plot(1:3)", intern = TRUE), "needs a display, or gnuplot", all = FALSE)
})

test_that("a figure is fig.width by fig.height inches at dpi, and isn't blank", {
  local_drawing_octave()
  skip_if_not_installed("png")
  dir <- withr::local_tempdir()
  chunk <- "```{octave, fig.width=6, fig.height=4, dpi=150}\nplot(1:3)\n```"
  # (no warning about gnuplot, or anything else)
  expect_no_match(knit_text(chunk, dir), "warning")
  picture <- png::readPNG(file.path(dir, "figure", "unnamed-chunk-1-1.png"))
  expect_equal(dim(picture)[1:2], c(600, 900))
  expect_gt(length(unique(c(picture[, , 1]))), 1)
  for (dev in c("svg", "pdf", "jpeg")) {
    knit_text(paste0("```{octave, dev='", dev, "'}\nplot(1:3)\n```"), dir)
    file <- file.path(dir, "figure", paste0("unnamed-chunk-1-1.", sub("e", "", dev)))
    expect_true(file.exists(file), info = dev)
  }
})

test_that("a figure's title is as large as it should be, whatever the dpi", {
  skip_if_not_installed("png")
  local_drawing_octave()
  skip_if(octave_run("disp(graphics_toolkit())", intern = TRUE) != "qt", "Octave doesn't draw with Qt")
  dir <- withr::local_tempdir()
  # the height of the title's first band of dark rows, in points
  height <- function(dpi) {
    knit_text(paste0("```{octave, dpi=", dpi, "}\nplot(1:3), title('A')\n```"), dir)
    picture <- png::readPNG(file.path(dir, "figure", "unnamed-chunk-1-1.png"))
    dark <- rle(rowSums(picture[, , 1] < 0.5) > 0)
    dark$lengths[dark$values][1] * 72 / dpi
  }
  # (an 11 point font's capitals are about 8 points high)
  for (dpi in c(72, 144, 150)) expect_equal(height(dpi), 8, tolerance = 0.2, info = dpi)
})

test_that("each figure shows after the last statement it was current for", {
  local_drawing_octave()
  out <- knit_text(c(
    "```{octave}",
    "x = 1:3;", "plot(x)", "title('one')", "",
    "figure", "bar(x)", "y = 2", "% the end",
    "```", "",
    "```{octave, error=TRUE}", "plot(x), hold on", "error('oops')", "```", "",
    "```{octave}", "plot(x)", "close all", "figure", "z = 1", "```"
  ))
  out <- gsub("\n+", "\n", gsub("!\\[[^]]*\\]\\(figure/unnamed-chunk-([^)]*)[.]png\\)", "<\\1>", out))
  expect_equal(trimws(out), paste(c(
    "``` octave", "x = 1:3;", "plot(x)", "title('one')", "```", "<1-1>",
    "``` octave", "figure", "bar(x)", "y = 2", "```", "```", "## y = 2", "```", "<1-2>",
    "``` octave", "% the end", "```",
    "``` octave", "plot(x), hold on", "error('oops')", "```", "```", "## error: oops", "```", "<2-1>",
    "``` octave", "plot(x)", "close all", "figure", "z = 1", "```", "```", "## z = 1", "```"
  ), collapse = "\n"))
  # figures stay open outside a chunk
  octave_run("plot(1:2)")
  expect_equal(octave_run("numel(findobj(0, 'type', 'figure'))", intern = TRUE), "ans = 1")
})
