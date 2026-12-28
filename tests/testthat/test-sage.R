# Sage takes seconds to start, so these tests share a session, except where they end it.
local_sage <- function() skip_if_no_driver("sage")
withr::defer(sage_restart(NULL), teardown_env())

sage <- function(...) as.vector(sage_run(c(...), intern = TRUE, timeout = 120))

test_that("Sage code means what it does at Sage's prompt, and carries over", {
  local_sage()
  sage_run(c("R.<a, b> = QQ[]", "f(t) = t^2", "h = 1/3 + 2^5"))
  expect_equal(sage("R.ideal(a^2 - b, a*b - 1).groebner_basis()"), "[a^2 - b, a*b - 1, b^2 - a]")
  expect_equal(sage("f(3); f", "h; [1..4]; 2 ^^ 3"), c("9", "t |--> t^2", "97/3", "[1, 2, 3, 4]", "1"))
  expect_equal(sage("factor(x^2 - 1)"), "(x + 1)*(x - 1)")
})

test_that("values print as at the prompt", {
  local_sage()
  expect_equal(sage("[matrix(2, [1, 2, 3, 4])]*2"), c("[", "[1 2]  [1 2]", "[3 4], [3 4]", "]"))
  # nothing for None, an assignment, a loop's values, or a line that ends in ;
  expect_equal(sage("None; k = 1", "for i in range(3): i", "", "5;", "6; # hidden", "7 # ;"), "7")
  expect_equal(sage("'a'; _ + 'b'"), c("'a'", "'ab'"))
  # as wide as R's output
  code <- "['x'*20]*3"
  expect_length(sage(code), 1)
  withr::with_options(list(width = 60), expect_length(sage(code), 3))
  expect_equal(sage("graphs.PetersenGraph()"), "Petersen graph: Graph on 10 vertices")
  expect_match(sage("time m = 2^10", "m"), "^Time: CPU|^1024$")
  # an example from Sage's documentation
  expect_equal(sage("    sage: for i in [2]:", "    ....:     print(i^3)", "    sage: i"), c("8", "2"))
})

test_that("each statement's output comes back with its lines", {
  local_sage()
  res <- run_sage(c(
    "s = '''a", "b'''", "", "# a comment", "t = 1 + \\", "  2; t", "if t == 3:", "  print('yes')", "",
    "  print([1,", "    2])", "@cached_function", "def f(x,", "      y):", "  return x + y", "f(1,", "  2)",
    "g(u,", "  v) = u + v", "{'a': 1,", " 'b': g}", "", "# the end"
  ))
  expect_equal(res$status, 0)
  expect_equal(res$starts, c(1L, 3L, 7L, 12L, 16L, 18L, 20L, 22L))
  expect_equal(res$units, c(
    "", "3\n", "yes\n[1, 2]\n", "", "3\n", "", "{'a': 1, 'b': (u, v) |--> u + v}\n", ""
  ))
  expect_equal(run_sage(c("", "# nothing"))$starts, 1L)
})

test_that("an error shows the chunk's own lines, and stops it", {
  local_sage()
  res <- run_sage(c("def inverse(n):", "    return \\", "        1/n", "", "'before'", "inverse(0)", "'after'"))
  expect_equal(res$status, 1)
  expect_equal(res$units, c("", "'before'\n", paste0(
    "Traceback (most recent call last):\n",
    "  File \"<stdin>\", line 6, in <module>\n    inverse(0)\n",
    "  File \"<stdin>\", line 2, in inverse\n    return \\\n",
    "ZeroDivisionError: rational division by zero\n"
  ), ""))
  # a function from an earlier chunk, and an error deep inside Sage
  expect_equal(sage("1", "inverse(0)")[c(3, 5)], c(
    "  File \"<stdin>\", line 2, in <module>", "  File \"<stdin>\", line 2, in inverse"
  ))
  expect_equal(sage("matrix(QQ, 2, 2, 'a')")[1:3], c(
    "Traceback (most recent call last):", "  File \"<stdin>\", line 1, in <module>", "    matrix(QQ, 2, 2, 'a')"
  ))
  # one that the code raised from another
  out <- sage("try:", "    1/0", "except ZeroDivisionError as e:", "    raise ValueError('mine') from e")
  expect_equal(grep("^[A-Z]", out, value = TRUE)[-c(1, 4)], c(
    "ZeroDivisionError: rational division by zero",
    "The above exception was the direct cause of the following exception:", "ValueError: mine"
  ))
})

test_that("with a syntax error, none of the code runs", {
  local_sage()
  sage_run("n = 0")
  bad <- function(...) run_sage(c("n = 1", ...))
  res <- bad("m = \\", "  2", "for i in range(3) print(i)")
  expect_equal(res$status, 2)
  expect_equal(failure(res), "sage found a syntax error, so none of the code ran")
  expect_match(res$output, "^  File \"<stdin>\", line 4\n    for i in range[(]3[)] print[(]i[)]\n")
  expect_match(res$output, "SyntaxError: .*\n$")
  # (Python only finds these as it compiles)
  expect_match(bad("", "return 3")$output, "line 3\n    return 3\n.*SyntaxError: 'return' outside function")
  expect_match(bad("s = '''a", "b")$output, "SyntaxError: unterminated triple-quoted string")
  expect_match(bad("  2")$output, "IndentationError: unexpected indent")
  for (magic in c("%time 2 + 2", "!ls", "factor?")) {
    expect_match(bad(magic)$output, "line 2\n.*SyntaxError: IPython's magics .* don't work in chunks")
  }
  expect_equal(sage("n"), "0")
})

test_that("warnings name the chunk's lines, and nothing inside Sage", {
  local_sage()
  # (the Mac app hides warnings, at its prompt too)
  sage_run(c("import warnings", "for kind in [UserWarning, SyntaxWarning]: warnings.simplefilter('default', kind)"))
  out <- sage("import warnings", "'\\l'", "warnings.warn('careful')")
  expect_match(out[1], "^<stdin>:2: SyntaxWarning: .*invalid escape sequence")
  expect_equal(out[2:5], c("  '\\l'", "'\\\\l'", "<stdin>:3: UserWarning: careful", "  warnings.warn('careful')"))
  expect_equal(
    sage("import sage.all, warnings", "warnings.warn_explicit('x', UserWarning, sage.__file__, 1)"),
    "UserWarning: x"
  )
})

test_that("output comes back in order and whole", {
  local_sage()
  out <- sage(
    "import os, sys, ctypes", "print('a'); os.system('echo b'); print('c')",
    "ctypes.CDLL(None).printf(b'from C\\n');", "print('d', file=sys.stderr)", "print('no newline', end='')"
  )
  expect_equal(out, c("a", "b", "0", "c", "from C", "d", "no newline"))
  expect_equal(sage("print('\u00e9 \u221e')", "'\u6570'"), c("\u00e9 \u221e", "'\u6570'"))
  expect_equal(nchar(sage("print('x' * 3000000)")), 3000000)
  # what a thread prints between runs, and what other processes do with the session's code
  sage_run(c("import threading, time", "def late():", "    time.sleep(1); print('late')", "threading.Thread(target=late).start()"))
  Sys.sleep(2)
  expect_equal(sage("'next'"), c("late", "'next'"))
  expect_equal(sage("os.fork();", "2"), "2")
  expect_equal(sage("@parallel(2)", "def sq(n): return n^2", "sorted(r for _, r in sq([1, 2, 3]))"), "[1, 4, 9]")
})

test_that("code can't get at conch's own input and output", {
  local_sage()
  expect_equal(sage("input('? ')")[4], "EOFError: EOF when reading a line")
  expect_equal(sage("import sys", "sys.stdin.read()"), "''")
  expect_equal(sage("sys.argv, sys.path[0], __name__"), "([''], '', '__main__')")
  expect_equal(sage("[n for n in dir() if 'conch' in n.lower()], 'CONCH_TOKEN' in os.environ"), "([], False)")
  sage_run(c("keep = sys.stdout", "sys.stdout = open(os.devnull, 'w')", "print('gone')"))
  expect_equal(sage("sys.stdout = keep", "'back'"), "'back'")
  sage_run("os.close(1)", session = "closed", timeout = 120)
  expect_match(sage_run("3", session = "closed", intern = TRUE, timeout = 20), "", all = FALSE)
  sage_restart("closed")
})

test_that("a session reads the document's files, and not the user's init.sage", {
  local_sage()
  dir <- withr::local_tempdir()
  withr::local_dir(dir)
  dir.create("dot_sage")
  cat("from_init = 1\n", file = "dot_sage/init.sage")
  cat("def cube(n):\n    return n^3\n\ndef fail():\n    return 1/0\n", file = "defs.sage")
  cat("answer = 42\n", file = "helper_module.py")
  withr::local_envvar(DOT_SAGE = file.path(dir, "dot_sage"))
  run <- function(...) as.vector(sage_run(c(...), session = "files", intern = TRUE, timeout = 120))
  withr::defer(sage_restart("files"))
  expect_equal(run("'from_init' in globals()"), "False")
  expect_equal(run("load('defs.sage')", "cube(3)", "import helper_module", "helper_module.answer"), c("27", "42"))
})

test_that("values can come as TeX or drawn with characters", {
  local_sage()
  tex <- function(...) as.vector(sage_run(c(...), intern = TRUE, form = "tex"))
  expect_equal(tex("x^2/2"), "\\frac{1}{2} \\, x^{2}")
  expect_equal(tex("matrix(2, [1, 2, 3, 4])"), "\\left(\\begin{array}{rr} 1 & 2 \\\\ 3 & 4 \\end{array}\\right)")
  # without the macros that only Sage has; and text stays text
  expect_equal(tex("GF(5), QQbar", "'abc'"), c("\\left(\\mathbf{F}_{5}, \\overline{\\mathbf{Q}}\\right)", "'abc'"))
  expect_equal(sage_run("x^2", intern = TRUE, form = "ascii_art"), c(" 2", "x "))
  withr::with_options(list(conch.sage.form = "unicode_art"), {
    expect_equal(sage_run("matrix(2, [1, 2, 3, 4])", intern = TRUE), c("\u239b1 2\u239e", "\u239d3 4\u23a0"))
  })
  expect_equal(sage("show(x^2)"), "x^2")
  expect_error(sage_run("1", form = "net"), "`form` must be")
})

test_that("ending the session, and code that takes too long, start a new one", {
  local_sage()
  run <- function(..., timeout = 120) as.vector(sage_run(c(...), session = "end", intern = TRUE, timeout = timeout))
  withr::defer(sage_restart("end"))
  run("w = 1")
  expect_error(run("w", "quit", "2"), "sage session ended with exit status 0 \\(`quit`, or a crash\\).*:\n1")
  expect_equal(run("'w' in globals()"), "False")
  expect_error(run("3", "while True: pass", timeout = 1), "within 1 seconds.*:\n3")
  # (one of Sage's integers)
  expect_error(run("sys.exit(3)", "import sys", "sys.exit(3)"), "NameError|exit status 3")
})

test_that("a Sage that doesn't start says why", {
  skip_on_os("windows")
  dir <- withr::local_tempdir()
  fake <- function(...) {
    path <- file.path(dir, "sage")
    writeLines(c("#!/bin/sh", ...), path)
    Sys.chmod(path, "755")
    path
  }
  start <- function(...) run_sage("1", session = "fake", path = fake(...), timeout = 1)
  expect_error(start("echo no library", "exit 3"), "sage exited with status 3 as it started:\nno library")
  expect_error(start("sleep 20"), "Sage didn't start within 1 seconds. Its first start on a computer")
  expect_null(sessions$sage$fake)
})

test_that("sage chunks take the options shell chunks do", {
  local_sage()
  md <- knit_text(c(
    "```{sage}", "p = x^2 + 1", "p", "p(x=2)", "```", "",
    "```{sage, comment = ''}", "p", "```", "",
    "```{sage, results = 'hold'}", "p", "3", "```", "",
    "```{sage, form = 'tex'}", "sqrt(p)", "```", "",
    "```{sage}", "show('The root is', sqrt(p))", "```", "",
    "```{sage, error = TRUE}", "4", "nope", "5", "```", "",
    "```{sage, collapse = TRUE}", "6", "", "7", "```", "",
    "```{sage, eval = FALSE}", "never", "```"
  ))
  # (colored as Python)
  expect_match(md, "``` python\np = x^2 + 1\np\n```\n\n```\n## x^2 + 1\n```\n\n``` python\np(x=2)\n```\n\n```\n## 5\n```", fixed = TRUE)
  expect_match(md, "\n```\nx^2 + 1\n```", fixed = TRUE)
  expect_match(md, "p\n3\n```\n\n```\n## x^2 + 1\n## 3\n```", fixed = TRUE)
  expect_match(md, "sqrt(p)\n```\n\n\n$$\n\\sqrt{x^{2} + 1}\n$$\n", fixed = TRUE)
  expect_match(md, "\n$$\n\\text{The root is}\\ \\sqrt{x^{2} + 1}\n$$\n", fixed = TRUE)
  expect_match(md, "## NameError: name 'nope' is not defined\n```\n\n``` python\n5\n```", fixed = TRUE)
  expect_match(md, "``` python\n6\n## 6\n\n7\n## 7\n```", fixed = TRUE)
  expect_match(md, "``` python\nnever\n```", fixed = TRUE)
  expect_error(
    knit_text(c("```{sage, error = FALSE}", "1", "nope", "```")),
    "sage stopped at an error:\n1\nTraceback"
  )
})

test_that("plots become the chunk's figures", {
  local_sage()
  dir <- withr::local_tempdir()
  md <- knit_text(c(
    "```{sage fig, fig.width = 4, fig.height = 3, dpi = 100}", "P = plot(sin(x), (x, 0, 5)); P", "P.show(figsize=[2, 1])",
    "sphere()", "1", "show(graphs.PetersenGraph())", "```", "",
    "```{sage mpl, fig.width = 4, fig.height = 3, dpi = 100}", "import matplotlib.pyplot as plt", "plt.plot([1, 2]);", "plt.show()", "2",
    "plt.plot([2, 1]);", "print(3)", "```", "",
    "```{sage svg, dev = 'svg'}", "P", "sphere()", "```", "",
    "```{sage pdf, dev = 'pdf'}", "P", "```", "",
    "```{sage jpeg, dev = 'jpeg'}", "P", "plt.plot([2, 1]);", "```"
  ), dir)
  files <- regmatches(md, gregexpr("figure/[^)\"]+", md))[[1]]
  expect_equal(basename(files), c(
    "fig-1.png", "fig-2.png", "fig-3.png", "fig-4.png", "mpl-1.png", "mpl-2.png",
    "svg-1.svg", "svg-2.png", "pdf-1.pdf", "jpeg-1.jpeg", "jpeg-2.jpeg"
  ))
  expect_true(all(file.size(file.path(dir, files)) > 1000))
  # width and height, from the PNG's header
  size <- function(file) {
    bytes <- as.integer(readBin(file.path(dir, "figure", file), "raw", 24)[17:24])
    c(sum(bytes[1:4] * 256^(3:0)), sum(bytes[5:8] * 256^(3:0)))
  }
  expect_true(all(abs(size("fig-1.png") - c(400, 300)) < 20))
  expect_true(all(abs(size("fig-2.png") - c(200, 100)) < 20))
  expect_equal(size("fig-3.png"), c(400, 300))
  expect_true(all(abs(size("mpl-1.png") - c(400, 300)) < 60)) # (without its empty margins)
  # each right after its statement
  expect_match(md, "\nplt.show()\n```\n\n![plot of chunk mpl](figure/mpl-1.png)\n\n``` python\n2\n", fixed = TRUE)
  expect_match(md, "print(3)\n```\n\n```\n## 3\n```\n\n![plot of chunk mpl](figure/mpl-2.png)", fixed = TRUE)
  # sage_run() has nowhere to put one
  expect_equal(sage("plot(sin)"), "Graphics object consisting of 1 graphics primitive")
})

test_that("a chunk's figure options don't undo what the code sets itself", {
  local_sage()
  dir <- withr::local_tempdir()
  knit_text(c(
    "```{sage}", "plt.rcParams['figure.figsize'] = [2, 1]", "```", "",
    "```{sage own, fig.width = 4, fig.height = 3, dpi = 100}", "plt.plot([1, 2]);", "```", "",
    "```{sage}", "plt.rcdefaults()", "```"
  ), dir)
  bytes <- as.integer(readBin(file.path(dir, "figure", "own-1.png"), "raw", 24)[17:24])
  expect_equal(bytes[c(1:3, 5:7)], rep(0, 6))
  expect_true(all(abs(bytes[c(4, 8)] - c(200, 100)) < 30))
})

test_that("a cached sage chunk still has its effects", {
  local_sage()
  dir <- withr::local_tempdir()
  text <- c("```{sage a, cache = TRUE}", "cached = 5", "```", "", "```{sage b}", "cached", "```")
  expect_match(knit_text(text, dir), "## 5")
  sage_run("del cached")
  expect_match(knit_text(text, dir), "## 5")
})

test_that("a sage chunk runs by itself in RStudio", {
  local_sage()
  withr::local_options(rstudio.notebook.executing = TRUE)
  run <- function(...) eng_sage(list(engine = "sage", code = c(...), eval = TRUE))
  expect_equal(run("i = 2", "i", "i + 1"), list("2\n3\n"))
  out <- run("i", "nope")
  expect_match(out[[1]], "^2\nTraceback")
  expect_equal(conditionMessage(out[[2]]), "Error: sage stopped at an error\n")
})

test_that("conch finds Sage by its path, its folder or its app", {
  dir <- normalizePath(withr::local_tempdir())
  make <- function(...) {
    path <- file.path(dir, ...)
    dir.create(dirname(path), recursive = TRUE, showWarnings = FALSE)
    file.create(path)
    path
  }
  program <- make("env", "bin", "sage")
  withr::local_options(conch.sage = file.path(dir, "env"))
  expect_equal(shell_path("sage"), program)
  expect_equal(shell_path("sage", "/no/such"), "/no/such")
  inside <- "Contents/Frameworks/Sage.framework/Versions/Current/venv/bin/sage"
  old <- make("SageMath-10-9.app", inside)
  app <- make("SageMath-10-10.app", inside)
  expect_equal(sage_in(file.path(dir, "SageMath-10-9.app")), old)
  expect_equal(mac_sages(dir), file.path(dir, c("SageMath-10-10.app", "SageMath-10-9.app")))
  conda <- make("miniforge3", "envs", "sage", "bin", "sage")
  expect_equal(conda_sages(dir), file.path(dir, "miniforge3", "envs", "sage"))
  # conda's Sage needs its folder on the PATH
  skip_on_os("windows") # (where Sage only runs in WSL)
  withr::local_envvar(PATH = "/usr/bin")
  expect_equal(sage_env(conda)[["PATH"]], paste0(dirname(conda), ":/usr/bin"))
  withr::local_envvar(PATH = paste0("/usr/bin:", dirname(conda)))
  expect_equal(sage_env(conda)[["PATH"]], Sys.getenv("PATH"))
})

test_that("conch says so if there's no Sage", {
  withr::local_envvar(PATH = "/nonexistent", HOME = withr::local_tempdir())
  local_mocked_bindings(sage_in = function(path) "")
  withr::local_options(conch.sage = NULL)
  expect_error(shell_path("sage"), "can't find Sage; set `options(conch.sage = )`", fixed = TRUE)
  expect_equal(conda_sages("/nonexistent"), character())
})

test_that("a vhs chunk can't record Sage yet, and says so", {
  expect_error(shell_start("sage", "default", tempdir()), "can't record Sage sessions yet")
})
