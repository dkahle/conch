local_singular <- function(env = parent.frame()) local_fresh_sessions("singular", env)

test_that("the current ring, ideals and procedures carry over between calls", {
  local_singular()
  singular_run(c("ring r = 0, (x, y), dp;", "ideal i = x2 - y, xy - 1;"))
  expect_equal(singular_run("groebner(i);", intern = TRUE), c("_[1]=y2-x", "_[2]=xy-1", "_[3]=x2-y"))
  singular_run(c("proc degree_of(ideal j)", "{", "  return(vdim(std(j)));", "}"))
  expect_equal(singular_run("degree_of(i);", intern = TRUE), "3")
})

test_that("each statement's output comes back with its lines", {
  local_singular()
  res <- run_singular(c(
    "int i = 1; i;", "", "// a comment", "i = i +", "  1;", "if (i == 2) {", "  \"yes; {\";",
    "}", "else { i; }", "\"a // b\"; /* c;", "d */ i;", "i; i", "+ 1;"
  ))
  expect_equal(res$status, 0)
  expect_equal(res$starts, c(1L, 2L, 3L, 4L, 6L, 10L, 12L))
  expect_equal(res$units, c("1\n", "", "", "", "yes; {\n", "a // b\n2\n", "2\n3\n"))
})

test_that("statements end where Singular's scanner says they do", {
  starts <- function(...) singular_split(c(...))$starts
  expect_equal(starts("proc f(int a, list #)", "\"help; text\"", "{", "  a;", "}", "f(1);"), c(1, 6))
  expect_equal(starts("for (i=1; i<3; i++)", "{ i; }", "while (i<\")\")", "{ i++; }", "1;"), c(1, 3, 5))
  expect_equal(starts("string s = \"a;", "b\\\";", "c\";", "s;"), c(1, 4))
  # `help` and `?` take the rest of the line, and `forx` isn't `for`
  expect_equal(starts("? ring;", "forx = 1;", "help \"a;", "2;"), 1:4)
  # a backslash joins lines
  expect_equal(starts("1; // comment \\", "2;", "3;"), c(1, 3))
  # a comment in a block hides braces only if it's right after a brace or a string
  expect_equal(starts("if (1) {// }", "  1; }", "2;"), c(1, 3))
  expect_equal(starts("if (1) { 1; // }", "2;"), 1:2)
})

test_that("code that isn't finished doesn't run, and doesn't hang", {
  local_singular()
  bad <- list(
    c("\"abc;", "a string"), c("if (1) { 2;", "a {...} block"), c("/* 2;", "a /*...*/ comment"),
    c("for (i = 1;", "parentheses"), c("proc f(int a", "parentheses"), c("help", "a request for help")
  )
  for (b in bad) {
    out <- singular_run(c("1;", b[1]), intern = TRUE, timeout = 20)
    expect_equal(as.vector(out), c("1", sprintf("   ? the code ends inside %s, which starts on line 2", b[2])))
    expect_equal(attr(out, "status"), 1)
  }
  out <- singular_run(c("1;", "int k ="), intern = TRUE, timeout = 20)
  expect_equal(as.vector(out), c("1", "   ? the code ends in the middle of a statement (is a `;` missing?)"))
  expect_equal(singular_run("\"still here\";", intern = TRUE), "still here")
})

test_that("a character that would make Singular quit stops the code before it", {
  local_singular()
  out <- singular_run(c("\"\u00e9\"; // \u00e9", "print(\u201ca\u201d);", "2;"), intern = TRUE)
  expect_equal(as.vector(out), c(
    "\u00e9", "   ? Singular can't read the `\u201c` on line 2, outside of strings and comments"
  ))
  expect_equal(attr(out, "status"), 1)
})

test_that("an error stops the code; line numbers count from the top of it", {
  local_singular()
  res <- run_singular(c("int i = 1;", "if (i) {", "  i;", "}", "nope;", "3;"))
  expect_equal(res$status, 1)
  expect_equal(res$units, c("", "1\n", paste0(
    "   ? `nope` is undefined\n   ? error occurred in or before STDIN line 5: `nope;`\n"
  ), ""))
  expect_equal(singular_run("i;", intern = TRUE), "1")
  # a warning isn't an error
  out <- singular_run(c("i;", "int i = 2;"), intern = TRUE)
  expect_equal(out, c("1", "// ** redefining i (int i = 2;) STDIN:2"))
})

test_that("an error that Singular goes on after still counts", {
  local_singular()
  singular_run("proc p() { ERROR(\"too small\"); }")
  codes <- c("if (1) { ERROR(\"bad\"); }", "if (1) { p(); }", "execute(\"nope;\");", "< \"no/such/file\";")
  for (code in codes) {
    out <- singular_run(c(code, "\"next\";"), intern = TRUE)
    expect_equal(attr(out, "status"), 1)
    expect_match(out[1], "^   \\? ")
    expect_equal(out[length(out)], "next")
  }
  # (Singular catches its own crash)
  if (!is_windows()) {
    out <- singular_run(c("int k = system(\"sh\", \"kill -SEGV $PPID\");", "\"next\";"), intern = TRUE)
    expect_equal(attr(out, "status"), 1)
  }
  # what the code prints isn't an error, whatever it looks like
  text <- "   ? error occurred in or before STDIN line 1: `nope;`"
  expect_equal(singular_run(sprintf('"%s";', text), intern = TRUE), text)
})

test_that("a file that the code reads with < runs in the session, and isn't echoed", {
  local_singular()
  dir <- withr::local_tempdir()
  withr::local_dir(dir)
  cat("int a = 1;\na;\nproc f(int n)\n{\n  return(n + a);\n}\n\"end\";", file = "defs.sing")
  expect_equal(singular_run(c("0;", "< \"defs.sing\";", "f(1);"), intern = TRUE), c("0", "1", "end", "2"))
  # (text of the same form, but not of that file)
  expect_equal(singular_run("\"defs.sing   1> int b;\";", intern = TRUE), "defs.sing   1> int b;")
})

test_that("code that asks for input goes on without any", {
  local_singular()
  out <- singular_run(c("string s = read(\"\");", "size(s);", "~;", "\"on\";"), intern = TRUE, timeout = 20)
  expect_equal(out, c("? 1", "", "-- break point in STDIN --", "on"))
})

test_that("Singular's scanner can't stay stuck in a string", {
  local_singular()
  # (nonsense, found by trying a lot of it: it's still in one after the error)
  code <- c("int i;", "for (i=1; i<2; i++) { }*/for\"/*a\";{;*/while (i<0) { i;", "}")
  out <- singular_run(code, intern = TRUE, timeout = 20)
  expect_equal(attr(out, "status"), 1)
  expect_equal(singular_run("\"still here\";", intern = TRUE, timeout = 20), "still here")
})

test_that("quitting, and a computation that takes too long, end the session", {
  local_singular()
  singular_run("int i = 1;")
  expect_error(singular_run(c("i;", "quit;", "2;"), intern = TRUE), "session ended \\(`quit` or `exit`\\).*:\n1")
  expect_equal(singular_run("defined(i);", intern = TRUE), "0")
  expect_error(singular_run(c("3;", "while (1) { }"), timeout = 1), "within 1 seconds.*:\n3")
  expect_equal(singular_run("4;", intern = TRUE), "4")
})

test_that("singular chunks take the options shell chunks do", {
  local_singular()
  md <- knit_text(c(
    "```{singular}", "ring r = 0, (x, y), dp;", "poly f = x2 + y;", "f;", "f + 1;", "```", "",
    "```{singular, comment = ''}", "f;", "```", "",
    "```{singular, results = 'hold'}", "f;", "2;", "```", "",
    "```{singular, session = 'other'}", "defined(f);", "```", "",
    "```{singular, error = TRUE}", "1;", "nope;", "3;", "```"
  ))
  expect_match(md, "f;\n```\n\n```\n// x2+y\n```\n\n``` singular\nf + 1;\n```\n\n```\n// x2+y+1\n```", fixed = TRUE)
  expect_match(md, "\n```\nx2+y\n```", fixed = TRUE)
  expect_match(md, "f;\n2;\n```\n\n```\n// x2+y\n// 2\n```", fixed = TRUE)
  expect_match(md, "defined(f);\n```\n\n```\n// 0\n```", fixed = TRUE)
  expect_match(md, "line 2: `nope;`\n```\n\n``` singular\n3;\n```", fixed = TRUE)
  expect_error(
    knit_text(c("```{singular, error = FALSE}", "1;", "nope;", "```")),
    "singular stopped at an error:\n1\n   \\? `nope` is undefined"
  )
  expect_error(knit_text(c("```{singular, error = FALSE, timeout = 1}", "while (1) { }", "```")), "within 1 seconds")
})

test_that("a cached singular chunk still has its effects", {
  local_singular()
  dir <- withr::local_tempdir()
  text <- c("```{singular a, cache = TRUE}", "int i = 5;", "```", "", "```{singular b}", "i;", "```")
  expect_match(knit_text(text, dir), "// 5")
  singular_restart()
  expect_match(knit_text(text, dir), "// 5")
})

test_that("a singular chunk runs by itself in RStudio", {
  local_singular()
  withr::local_options(rstudio.notebook.executing = TRUE)
  run <- function(...) eng_singular(list(engine = "singular", code = c(...), eval = TRUE))
  expect_equal(run("int i = 2;", "i;", "i + 1;"), list("2\n3\n"))
  out <- run("i;", "nope;")
  expect_match(out[[1]], "^2\n   \\? `nope`")
  expect_equal(conditionMessage(out[[2]]), "Error: singular stopped at an error\n")
})

test_that("conch finds Singular by its path or its folder", {
  dir <- withr::local_tempdir()
  dir.create(file.path(dir, "bin"))
  file.create(file.path(dir, "bin", "Singular"))
  withr::local_options(conch.singular = dir)
  expect_equal(shell_path("singular"), file.path(dir, "bin", "Singular"))
  expect_equal(shell_path("singular", "/no/such"), "/no/such")
})

test_that("a vhs chunk can't record Singular yet, and says so", {
  expect_error(shell_start("singular", "default", tempdir()), "can't record Singular sessions yet")
})
