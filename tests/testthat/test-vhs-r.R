test_that("with shell: R, a recording starts as a copy of the document's R", {
  local_fresh_sessions("bash")
  vhs <- local_fake_vhs()
  # (R's own tests set the first, and conch's the second)
  withr::local_envvar(R_TESTS = "no-such-file", TESTTHAT = "true", R_PROFILE_USER = "mine.R")
  withr::local_options(digits = 4, width = 33)
  withr::local_package("splines")
  loadNamespace("stats4")
  withr::local_seed(1)
  bash_run("x='from bash'")
  folder <- normalizePath(withr::local_tempdir())
  setup <- c(
    "```{r}", "x <- c(a = 1, b = 2)", "count <- function() x[['a']] + 1", ".hidden <- 'é \"q\"'",
    "df <- data.frame(n = 1:2)", "```", ""
  )
  tape <- type_lines(
    "x", "count()", ".hidden", "df$n", "x[['a']] <- 10", "count()", "getwd()", "pi", "getOption('width')",
    "'package:splines' %in% search()", "'package:conch' %in% search()",
    "c('package:stats4' %in% search(), 'stats4' %in% loadedNamespaces())",
    "Sys.getenv(c('TESTTHAT', 'R_TESTS', 'R_PROFILE_USER', 'CONCH_STATE'), NA)",
    "plot(1)", "runif(1) == as.numeric(Sys.getenv('NEXT'))", "ls()"
  )
  withr::local_envvar(NEXT = withr::with_seed(1, format(runif(1), digits = 22)))
  withr::local_dir(folder)
  knit_text(c(setup, tape_chunk(tape, options = "shell='R'")), folder)
  expect_true("Set Shell bash" %in% vhs$tape())
  expect_true("Wait+Screen@120s /^[^^]*[^^\\s][^^]*$/" %in% vhs$tape())
  out <- vhs$ran()
  after <- function(line, n = 1) out[which(out == paste(">", line))[1] + seq_len(n)]
  expect_equal(after("x", 2), c("a b ", "1 2 "))
  expect_equal(after("count()"), "[1] 2")
  expect_equal(after(".hidden"), "[1] \"é \\\"q\\\"\"")
  expect_equal(after("df$n"), "[1] 1 2")
  # the document's functions see what the tape changes
  expect_equal(out[max(which(out == "> count()")) + 1], "[1] 11")
  expect_equal(after("getwd()"), sprintf("[1] \"%s\"", folder))
  expect_equal(after("pi"), "[1] 3.142")
  # (a terminal's width, not the document's; here there's no terminal)
  expect_equal(after("getOption('width')"), "[1] 80")
  expect_equal(after("'package:splines' %in% search()"), "[1] TRUE")
  expect_equal(after("'package:conch' %in% search()"), "[1] FALSE")
  expect_equal(after("c('package:stats4' %in% search(), 'stats4' %in% loadedNamespaces())"), "[1] FALSE  TRUE")
  expect_match(paste(out, collapse = "\n"), "TESTTHAT +R_TESTS +R_PROFILE_USER +CONCH_STATE *\n *NA +NA +\"mine.R\" +NA")
  expect_equal(after("runif(1) == as.numeric(Sys.getenv('NEXT'))"), "[1] TRUE")
  expect_equal(after("ls()"), "[1] \"count\" \"df\"    \"x\"    ")
  expect_no_match(vhs$messages(), "Error|Warning")
  expect_false(file.exists(file.path(folder, "Rplots.pdf")))
})

test_that("Set Shell R works too, and what R can't copy gives a warning", {
  local_fresh_sessions("bash")
  vhs <- local_fake_vhs()
  knit_text(tape_chunk("Set Width 900", "Set Shell \"R\"", type_lines("R.version$language")))
  expect_equal(grep("Shell", vhs$tape(), value = TRUE), "Set Shell bash")
  expect_match(vhs$ran(), "[1] \"R\"", fixed = TRUE, all = FALSE)
  withr::local_envvar(NO_COLOR = "1")
  for (colors in c(TRUE, FALSE)) {
    knit_text(tape_chunk(type_lines("Sys.getenv('NO_COLOR', 'unset')"), options = paste0("shell='R', colors=", colors)))
    expect_match(vhs$ran(), if (colors) "[1] \"unset\"" else "[1] \"1\"", fixed = TRUE, all = FALSE)
  }
  # a package that can't be attached there, as after pkgload::load_all()
  gone <- attach(NULL, name = "package:notInstalled")
  withr::defer(detach("package:notInstalled", character.only = TRUE))
  expect_warning(
    knit_text(tape_chunk(type_lines("1 + 1"), options = "shell='r'")),
    "isn't a full copy:\ncouldn't attach the package notInstalled: "
  )
  expect_match(vhs$ran(), "[1] 2", fixed = TRUE, all = FALSE)
})

test_that("R's state can come from the global environment", {
  # (in an R of its own, so as to leave this one's global environment alone)
  state <- file.path(withr::local_tempdir(), "state")
  code <- withr::local_tempfile(fileext = ".R")
  writeLines(c(
    "x <- 5", "f <- function() x", "setClass('P', representation(n = 'numeric'))",
    "setMethod('show', 'P', function(object) cat('P of', object@n, '\\n'))", "p <- new('P', n = 3)",
    "local({", "r_options <- 'digits'", paste("r_state <-", paste(deparse(r_state), collapse = "\n")),
    sprintf("r_state(%s, globalenv())", encodeString(state, quote = "'")), "})"
  ), code)
  rscript <- file.path(R.home("bin"), "Rscript")
  processx::run(rscript, c("--vanilla", code), env = c("current", R_TESTS = ""))
  res <- processx::run(
    rscript, c("--no-environ", "-e", "x <- 6; f(); p"),
    env = c("current", CONCH_STATE = state, R_PROFILE_USER = system.file("start.R", package = "conch"), R_TESTS = "")
  )
  expect_match(gsub("\r", "", res$stdout), "[1] 6\nP of 3 \n", fixed = TRUE)
  expect_false(file.exists(file.path(dirname(state), "problems")))
})

# ---- with a real vhs ----

test_that("VHS records a copy of the document's R, as wide as the terminal", {
  skip_if_no_vhs()
  local_format("html")
  dir <- withr::local_tempdir()
  seen <- file.path(dir, "seen.txt")
  knit_text(c(
    "```{r}", "x <- 'from the document'", "```", "",
    tape_chunk(
      "Set Width 900", "Set FontSize 30",
      sprintf("Type `writeLines(c(x, interactive(), getOption('width'), getOption('prompt')), '%s')`", seen),
      "Enter", "Sleep 1s",
      options = "demo, shell='R'"
    )
  ), dir)
  expect_true(file.exists(file.path(dir, "figure/demo-1.mp4")))
  seen <- readLines(seen)
  expect_equal(seen[1:2], c("from the document", "TRUE"))
  expect_lt(as.integer(seen[3]), 70)
  # (the color of the shells' prompt)
  expect_match(seen[4], "38;2;90;86;224m\002> \001", fixed = TRUE)
  # the codes around it don't show, nor does how it started
  expect_match(record_text_of(type_lines("1 + 1"), "shell='R'"), "(^|\n)> 1 [+] 1\n\\[1\\] 2\n>")
})
