local_gap <- function(env = parent.frame()) local_fresh_sessions("gap", env)

test_that("variables and functions carry over between calls", {
  local_gap()
  gap_run(c("g := SymmetricGroup(4);;", "half := function(h)", "  return Size(h) / 2;", "end;;"))
  expect_equal(gap_run("half(g);", intern = TRUE), "12")
  expect_equal(gap_run("half(DerivedSubgroup(g));", intern = TRUE), "6")
})

test_that("values show as at GAP's prompt", {
  local_gap()
  code <- c("x := 3;", "x := 4;;", "x + 1;", "\"a\\\"b\";", "Print(\"a\\n\");", "fail;", "x -> x;")
  expect_equal(
    run_gap(code)$units,
    c("3\n", "", "5\n", "\"a\\\"b\"\n", "a\n", "fail\n", "function( x ) ... end\n")
  )
  out <- gap_run(c("10;; 20;; 30;;", "[last, last2, last3];", "time < 1000;"), intern = TRUE)
  expect_equal(out, c("[ 30, 20, 10 ]", "true"))
  expect_equal(gap_run("Print(\"no newline\");", intern = TRUE), "no newline")
})

test_that("each statement's output comes back with its lines", {
  local_gap()
  res <- run_gap(c(
    "i := 1;; i;", "", "# a comment; with", "# more", "i := i +", "  1;", "if i = 2 then # yes; fi;",
    "  Print(\"yes; fi;\\n\");", "fi; i;", "for j in [1, 2] do", "  Print(j, \"\\n\");", "od;",
    "\"\"\"a \" ; b\"\"\"; 'c'; '\\''; '\"'; i; # c", "i;", "", "# the end"
  ))
  expect_equal(res$status, 0)
  expect_equal(res$starts, c(1L, 2L, 7L, 10L, 13L, 14L, 15L))
  expect_equal(res$units, c(
    "1\n", "2\n", "yes; fi;\n2\n", "1\n2\n", "\"a \\\" ; b\"\n'c'\n'''\n'\\\"'\n2\n", "2\n", ""
  ))
  expect_equal(run_gap("# only a comment")$units, "")
  expect_equal(run_gap(c("", ""))$units, "")
})

test_that("statements end where GAP's own parser says they do", {
  local_gap()
  starts <- function(...) run_gap(c(...))$starts
  expect_equal(starts("f := function(a)", "  local b; b := x -> x;", "  return b(a);", "end;", "f(1);"), c(1, 5))
  expect_equal(starts("i := 0;;", "repeat", "  i := i + 1;", "until i = 2;", "i;"), c(1, 2, 5))
  expect_equal(starts("while i > 0 do", "  if i = 1 then i := 0; else i := 1; fi;", "od;", "i;"), c(1, 4))
  expect_equal(starts("r := rec(a := 1,", "  \\end := function() return 2; end);;", "r.\\end();"), c(1, 3))
  # a backslash joins lines, except in a comment
  expect_equal(starts("\"a\\", "b\";", "1; # \\", "2;"), c(1, 3, 4))
  expect_equal(starts("?SizeBlist; 1;", "2;"), 1:2)
})

test_that("an error stops the code; line numbers count from the top of it", {
  local_gap()
  res <- run_gap(c("x := 1;", "f := function(a)", "  return a / 0;", "end;;", "f(x);", "3;"))
  expect_equal(res$status, 1)
  expect_equal(res$units[c(1, 2, 4)], c("1\n", "", ""))
  expect_match(res$units[3], "^Error, Rational operations: <divisor> must not be zero")
  expect_match(res$units[3], "stdin*:3", fixed = TRUE)
  expect_match(res$units[3], "\n called from read-eval loop at *stdin*:5\n", fixed = TRUE)
  # nothing of conch's, nor of the break loop that GAP's prompt has
  expect_no_match(res$units[3], "conch|brk>|return;|quit|stream")
  # a function remembers its lines, and there's no break loop if the code asks for one, either
  out <- gap_run(c("BreakOnError := true;;", "", "f(x);"), intern = TRUE, timeout = 20)
  expect_equal(attr(out, "status"), 1)
  expect_match(out, "*stdin*:3", fixed = TRUE, all = FALSE)
  expect_equal(gap_run("x;", intern = TRUE), "1")
  # an error while a value prints is one too
  code <- c("InstallMethod(ViewObj, [IsPerm], function(p) Error(\"can't show it\"); end);", "(1,2);", "4;")
  out <- gap_run(code, intern = TRUE)
  expect_equal(attr(out, "status"), 1)
  expect_match(out[1], "^Error, can't show it")
  expect_false(any(out == "4"))
})

test_that("with a syntax error, none of the code runs", {
  local_gap()
  res <- run_gap(c("Print(\"ran\\n\");", "", "1 + ;", "3;"))
  expect_equal(res$status, 2)
  expect_equal(res$units, c(
    "", "Syntax error: expression expected in *stdin*:3\n1 + ;\n    ^\n", ""
  ))
  said <- function(...) {
    out <- gap_run(c("Print(\"ran\\n\");", ...), intern = TRUE, timeout = 20)
    expect_equal(attr(out, "status"), 2)
    sub("^Syntax error: ", "", out[1])
  }
  expect_equal(said("x := 3 4;"), "; expected in *stdin*:2")
  expect_equal(said("Size([1]) + 2 2;"), "; expected in *stdin*:2")
  expect_equal(said("[1, 2;"), "] expected in *stdin*:2")
  expect_equal(said("local x;"), "expression expected in *stdin*:2")
  expect_equal(said("break;"), "'break' statement not enclosed in a loop in *stdin*:2")
  # code that isn't finished
  expect_equal(said("", "1 + 1"), "; expected in *stdin*:3")
  expect_match(said("if true then", "  x := 1;"), "'if' statement: .* expected in \\*stdin\\*:3$")
  expect_match(said("x := \"abc;", "2;"), "String must not include <newline> in *stdin*:2", fixed = TRUE)
  expect_match(said("\"\"\"abc;", "2;"), "String must end with \"\"\"", fixed = TRUE)
  # the check doesn't warn about variables that don't have a value yet; GAP does, as at its prompt
  out <- gap_run("f := function() return conch_later; end;;", intern = TRUE)
  expect_equal(out, c(
    "Syntax warning: Unbound global variable in *stdin*:1", "f := function() return conch_later; end;;",
    "                       ^^^^^^^^^^^"
  ))
})

test_that("code that reads stdin gets its end", {
  local_gap()
  code <- c("s := InputTextFile(\"*stdin*\");;", "ReadLine(s);", "Exec(\"cat; echo on\");", "5;")
  expect_equal(gap_run(code, intern = TRUE, timeout = 20), c("fail", "on", "5"))
})

test_that("output arrives whole and in order", {
  local_gap()
  dir <- withr::local_tempdir()
  withr::local_dir(dir)
  code <- "Print(\"a\"); Exec(\"echo b\"); for i in [1, 2] do Print(i, \"\\n\"); Exec(\"echo c >&2\"); od;"
  expect_equal(gap_run(code, intern = TRUE), c("ab", "1", "c", "2", "c"))
  expect_equal(gap_run("\"\u00e9\u2713\"; Print(\"\u00e9\\n\");", intern = TRUE), c("\"\u00e9\u2713\"", "\u00e9"))
  out <- gap_run("for i in [1 .. 200000] do Print(i, \" and more\\n\"); od;", intern = TRUE)
  expect_equal(out, paste(1:200000, "and more"))
  expect_length(gap_run("Exec(\"seq 1 200000\");", intern = TRUE), 200000)
  # a file that takes the output, or a copy of it
  expect_equal(gap_run(c("OutputLogTo(\"log\");", "7;"), intern = TRUE, timeout = 20), "7")
  gap_run("OutputLogTo();")
  expect_equal(readLines("log"), "7")
  # what a program prints between runs comes with the next one
  gap_run("Exec(\"(sleep 0.2; echo late) &\");")
  Sys.sleep(0.6)
  expect_equal(gap_run("1;", intern = TRUE), c("late", "1"))
})

test_that("lines are as wide as R's, unless the code says otherwise", {
  local_gap()
  widest <- function(code = NULL) max(nchar(gap_run(c(code, "List([1 .. 99], x -> x ^ 2);"), intern = TRUE)))
  withr::local_options(width = 50)
  expect_true(widest() %in% 40:50)
  options(width = 100)
  expect_true(widest() %in% 90:100)
  options(width = 1e4)
  expect_gt(widest(), 400)
  expect_true(widest("SizeScreen([30]);;") %in% 20:30)
  options(width = 60)
  expect_true(widest() %in% 20:30)
})

test_that("a session starts in the working directory, without the user's own settings", {
  local_gap()
  home <- withr::local_tempdir()
  dir <- withr::local_tempdir()
  withr::local_dir(dir)
  withr::local_envvar(HOME = home, LC_ALL = NA, LC_CTYPE = NA, LANG = NA)
  root <- file.path(home, if (Sys.info()[["sysname"]] == "Darwin") "Library/Preferences/GAP" else ".gap")
  pkg <- file.path(root, "pkg", "conchtest")
  dir.create(pkg, recursive = TRUE)
  cat("from_gaprc := 1;;", file = file.path(root, "gaprc"))
  # but their packages are there
  cat("SetPackageInfo(rec(PackageName := \"conchtest\", Subtitle := \"\", Version := \"1.0\",
    Date := \"01/01/2026\", License := \"MIT\", PackageWWWHome := \"https://example.org\",
    ArchiveURL := \"https://example.org/a\", ArchiveFormats := \".tar.gz\",
    README_URL := \"https://example.org/r\", PackageInfoURL := \"https://example.org/i\",
    AbstractHTML := \"\", Status := \"dev\",
    PackageDoc := [], Dependencies := rec(GAP := \"4.12\", NeededOtherPackages := [],
    SuggestedOtherPackages := [], ExternalConditions := []), AvailabilityTest := ReturnTrue));",
    file = file.path(pkg, "PackageInfo.g"))
  cat("conchtest_value := 42;;", file = file.path(pkg, "init.g"))
  code <- c("IsBound(from_gaprc);", "LoadPackage(\"conchtest\");", "conchtest_value;", "\"\u00e9\";", "Exec(\"pwd\");")
  out <- gap_run(code, intern = TRUE)
  expect_equal(out[1:4], c("false", "true", "42", "\"\u00e9\""))
  expect_equal(basename(out[5]), basename(dir))
})

test_that("conch leaves none of its own variables, and its messages don't show", {
  local_gap()
  # (this one is GAP's)
  expect_equal(gap_run("Difference(NamesUserGVars(), [\"ProcessInitFiles\"]);", intern = TRUE), "[  ]")
  gap_restart()
  expect_equal(gap_run("1;", intern = TRUE), "1")
})

test_that("help prints, without a pager or colors", {
  local_gap()
  out <- gap_run(c("?SizeBlist", "1;"), intern = TRUE, timeout = 60)
  # (Debian's GAP has an error for that)
  skip_if(any(grepl("no matching entry|manual[.]six", out)), "GAP's manuals aren't installed")
  expect_match(out, "SizeBlist", all = FALSE)
  expect_no_match(out, "\033", fixed = TRUE)
  expect_equal(out[length(out)], "1")
})

test_that("quitting, and a computation that takes too long, end the session", {
  local_gap()
  for (quit in c("quit;", "QUIT;", "f := function() QuitGap(); end;; f();")) {
    gap_run("x := 1;")
    expect_error(gap_run(c("x;", quit, "2;"), intern = TRUE), "session ended with exit status 0 .*:\n1")
    expect_equal(gap_run("IsBound(x);", intern = TRUE), "false")
  }
  expect_error(gap_run("QuitGap(3);"), "session ended with exit status 3")
  gap_run("x := 1;;")
  expect_error(gap_run(c("3;", "while true do od;"), timeout = 1), "within 1 seconds.*:\n3")
  expect_equal(gap_run("4;", intern = TRUE), "4")
})

test_that("gap chunks take the options shell chunks do", {
  local_gap()
  md <- knit_text(c(
    "```{gap}", "g := SymmetricGroup(3);;", "Size(g);", "IsAbelian(g);", "```", "",
    "```{gap, comment = ''}", "Size(g);", "```", "",
    "```{gap, results = 'hold'}", "Size(g);", "2;", "```", "",
    "```{gap, session = 'other'}", "IsBound(g);", "```", "",
    "```{gap, error = TRUE}", "1;", "nope;", "3;", "```"
  ))
  expect_match(md, "Size(g);\n```\n\n```\n## 6\n```\n\n``` gap\nIsAbelian(g);\n```\n\n```\n## false\n```", fixed = TRUE)
  expect_match(md, "\n```\n6\n```", fixed = TRUE)
  expect_match(md, "Size(g);\n2;\n```\n\n```\n## 6\n## 2\n```", fixed = TRUE)
  expect_match(md, "IsBound(g);\n```\n\n```\n## false\n```", fixed = TRUE)
  expect_match(md, "at *stdin*:2\n```\n\n``` gap\n3;\n```", fixed = TRUE)
  expect_error(
    knit_text(c("```{gap, error = FALSE}", "1;", "nope;", "```")),
    "gap stopped at an error:\n1\nError, Variable: 'nope' must have a value"
  )
  expect_error(
    knit_text(c("```{gap, error = FALSE}", "1;", "nope", "```")),
    "gap found a syntax error, so none of the code ran:\nSyntax error: ; expected"
  )
  expect_error(knit_text(c("```{gap, error = FALSE, timeout = 1}", "while true do od;", "```")), "within 1 seconds")
})

test_that("a cached gap chunk still has its effects", {
  local_gap()
  dir <- withr::local_tempdir()
  text <- c("```{gap a, cache = TRUE}", "x := 5;", "```", "", "```{gap b}", "x + 1;", "```")
  expect_match(knit_text(text, dir), "## 6")
  gap_restart()
  expect_match(knit_text(text, dir), "## 6")
})

test_that("a gap chunk runs by itself in RStudio", {
  local_gap()
  withr::local_options(rstudio.notebook.executing = TRUE)
  run <- function(...) eng_gap(list(engine = "gap", code = c(...), eval = TRUE))
  expect_equal(run("x := 2;;", "x;", "x + 1;"), list("2\n3\n"))
  out <- run("x;", "nope;")
  expect_match(out[[1]], "^2\nError, Variable: 'nope'")
  expect_equal(conditionMessage(out[[2]]), "Error: gap stopped at an error\n")
})

test_that("conch finds GAP by its path or its folder", {
  skip_on_os("windows")
  dir <- withr::local_tempdir()
  expect_equal(gap_in(dir), "")
  dir.create(file.path(dir, "bin"))
  file.create(file.path(dir, "bin", "gap"))
  withr::local_options(conch.gap = dir)
  expect_equal(shell_path("gap"), file.path(dir, "bin", "gap"))
  # (where GAP was built)
  file.create(file.path(dir, "gap"))
  expect_equal(shell_path("gap"), file.path(dir, "gap"))
  expect_equal(shell_path("gap", "/no/such"), "/no/such")
})

test_that("without a GAP in the usual places, conch looks in folders in the home directory", {
  skip_on_os("windows")
  home <- withr::local_tempdir()
  withr::local_envvar(HOME = home, PATH = "/nonexistent")
  usual <- c("/opt/homebrew/bin/gap", "/usr/local/bin/gap", "/home/linuxbrew/.linuxbrew/bin/gap", "/usr/bin/gap")
  skip_if(any(file.exists(usual)) || length(Sys.glob(c("/opt/gap-4*", "/usr/local/gap-4*"))), "GAP is there")
  for (dir in c("miniforge3/bin", "gap-4.9.3", "gap-4.16.1")) {
    dir.create(file.path(home, dir), recursive = TRUE)
    file.create(file.path(home, dir, "gap"))
    expect_equal(gap_path(), file.path(home, dir, "gap"))
  }
})

test_that("a GAP that's too old says so", {
  local_gap()
  # (a driver that asks for a newer one than there is)
  driver <- readLines(driver_file("gap", "conch.g"))
  old <- withr::local_tempfile(fileext = ".g")
  writeLines(sub('"4.12"', '"99.1"', driver, fixed = TRUE), old)
  local_mocked_bindings(driver_file = function(...) old)
  expect_error(gap_run("1;", timeout = 30), "conch needs GAP 4.12 or later; this is GAP 4")
})

test_that("a vhs chunk can't record GAP yet, and says so", {
  expect_error(shell_start("gap", "default", tempdir()), "can't record GAP sessions yet")
})
