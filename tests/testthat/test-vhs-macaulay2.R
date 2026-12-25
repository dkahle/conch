# What the recorded M2 printed for a line that the tape typed, without the
# blank lines.
m2_said <- function(out, line) {
  x <- strsplit(sub(".*\033\\[3J", "", paste(out, collapse = "\n")), "\n")[[1]]
  at <- which(sub("^i+[0-9]+ : ", "", x) == line & grepl("^i+[0-9]+ : ", x))
  if (!length(at)) return(NULL)
  rest <- x[-seq_len(at[length(at)])]
  rest <- rest[seq_len(min(which(grepl("^i+[0-9]+ : ", rest)), length(rest) + 1) - 1)]
  rest[nzchar(rest)]
}

m2_chunk <- function(...) c("```{macaulay2, error=TRUE}", ..., "```", "")

test_that("with shell: macaulay2, a recording starts as a copy of the session", {
  local_fresh_sessions("macaulay2")
  vhs <- local_fake_vhs()
  folder <- normalizePath(withr::local_tempdir())
  other <- normalizePath(withr::local_tempdir())
  setup <- c(
    m2_chunk("R = QQ[x, y]", "I = ideal(x^2, y)", "k = 5;", "f = n -> n + k", "local' := 3"),
    # an error stops the chunk; the failed line keeps its number
    m2_chunk("random(2, R)", "error \"boom\"", "never = 1"),
    m2_chunk(
      "needsPackage \"SimplicialComplexes\";", "S = ZZ/101[a..d];", "use R;",
      "word = \"é \\\"q\\\" ^\"", "print word", "printWidth = 20;",
      sprintf("changeDirectory %s;", m2_quote(other))
    )
  )
  lines <- c(
    "o2", "o6", "f 1", "(ring x) === R", "word", "never", "currentDirectory()",
    "member(\"SimplicialComplexes\", toString \\ loadedPackages)", "k = 10;", "f 1",
    "(debuggingMode, topLevelMode === Standard)", "random 100000"
  )
  out <- knit_text(c(setup, tape_chunk(type_lines(lines), options = "shell='macaulay2'")), folder)
  expect_true("Set Shell bash" %in% vhs$tape())
  # (M2 can print any number of screens before it's ready)
  ready <- grep("^Wait[+]Screen@1[0-9][0-9]s /\\^\\\\s\\*i[+]\\[0-9\\][+] :\\\\s\\*[$]/$", vhs$tape())
  expect_length(ready, 1)

  ran <- vhs$ran()
  # it opens on a prompt, numbered on from the session's
  expect_equal(ran[1], "i15 : o2")
  expect_match(m2_said(ran, "o2"), "o15 = ideal \\(x , y\\)", all = FALSE)
  # what the document shows for its random polynomial
  shown <- strsplit(out, "\n")[[1]]
  shown <- shown[grep("^-- o6 = ", shown)]
  expect_equal(sub("o16 = ", "o6 = ", m2_said(ran, "o6")[2]), sub("^-- ", "", shown))
  expect_equal(m2_said(ran, "(ring x) === R"), "o18 = true")
  expect_equal(m2_said(ran, "word"), "o19 = é \"q\" ^")
  expect_equal(m2_said(ran, "never")[2], "o20 : Symbol")
  expect_equal(m2_said(ran, "currentDirectory()"), sprintf("o21 = %s/", other))
  expect_equal(m2_said(ran, "member(\"SimplicialComplexes\", toString \\ loadedPackages)"), "o22 = true")
  # the session's functions see what the tape changes, and only there
  expect_equal(m2_said(ran, "f 1"), "o24 = 11")
  expect_equal(m2_said(ran, "(debuggingMode, topLevelMode === Standard)")[1], "o25 = (false, true)")
  expect_equal(macaulay2_run("f 1", intern = TRUE), "o15 = 6")
  # even the random numbers go on as the session's do
  expect_equal(
    sub("o26", "o16", m2_said(ran, "random 100000")),
    macaulay2_run("random 100000", intern = TRUE)
  )
})

test_that("Set Shell m2 works too, for any session, and a new M2 when there's none", {
  local_fresh_sessions("macaulay2")
  vhs <- local_fake_vhs()
  folder <- normalizePath(withr::local_tempdir())
  tape <- type_lines("currentDirectory()", "x")
  knit_text(tape_chunk("Set Shell m2", tape), folder)
  expect_equal(grep("Shell", vhs$tape(), value = TRUE), "Set Shell bash")
  expect_equal(vhs$ran()[1], "i1 : currentDirectory()")
  expect_equal(m2_said(vhs$ran(), "currentDirectory()"), sprintf("o1 = %s/", folder))
  expect_false(is_live("macaulay2", "default"))

  macaulay2_run("x = 1;")
  macaulay2_run(c("x = 2;", "clearAll", "x = 3;", "listUserSymbols;"), session = "other")
  knit_text(tape_chunk(type_lines("x"), options = "shell='M2', session='other'"), folder)
  expect_equal(m2_said(vhs$ran(), "x"), "o5 = 3")
  # a session starts over after an exit, a timeout or a restart, and so does
  # what a recording copies
  expect_error(macaulay2_run("y = 1; exit 0"), "session ended")
  macaulay2_run("x = 4;")
  knit_text(tape_chunk(type_lines("y", "x"), options = "shell='m2'"), folder)
  expect_equal(m2_said(vhs$ran(), "y")[1], "o2 = y")
  expect_equal(m2_said(vhs$ran(), "x"), "o3 = 4")

  withr::local_options(conch.macaulay2 = "/no/such/M2")
  expect_error(
    knit_text(tape_chunk("Enter", options = "shell='m2', session='third', error=FALSE")),
    "can't find Macaulay2 at /no/such/M2"
  )
})

test_that("running a session's code again says what came out differently", {
  local_fresh_sessions("macaulay2")
  vhs <- local_fake_vhs()
  folder <- normalizePath(withr::local_tempdir())
  once <- file.path(folder, "once.txt")
  late <- file.path(folder, "late.txt")
  writeLines("5", once)
  withr::with_dir(folder, {
    macaulay2_run(c("a = 1;", sprintf("removeFile %s;", m2_quote(once)), "b = 2;"))
    macaulay2_run(sprintf("if not fileExists %s then error \"no file\"", m2_quote(late)))
    macaulay2_run("c = 3;")
  })
  record <- function(...) knit_text(tape_chunk(type_lines(...), options = "shell='m2'"), folder)
  # nothing from after the error, but all of the code after that
  expect_warning(
    record("(a, b, c)"),
    "isn't a full copy:\nrunning the session's code again stopped at an error.* in the code that starts: a = 1;$"
  )
  expect_equal(m2_said(vhs$ran(), "(a, b, c)")[1], "o5 = (1, b, 3)")
  # an error that's gone
  writeLines("5", once)
  writeLines("5", late)
  expect_warning(record("1 + 1"), "didn't stop at the error that was there before, in the code that starts: if not")

  macaulay2_restart()
  gone <- file.path(folder, "gone")
  dir.create(gone)
  withr::with_dir(gone, macaulay2_run("a = 1;"))
  unlink(gone, recursive = TRUE)
  expect_warning(record("a"), "the session's folder is gone: .*/gone")
  expect_equal(m2_said(vhs$ran(), "a"), "o2 = 1")
})

# M2 as the recording starts it, given code to run first and lines to type
start_m2 <- function(runs, typed, seconds = 60, env = NULL, edit = identity) {
  dir <- withr::local_tempdir()
  state <- file.path(dir, "state")
  m2_replay(list(seed = "1", runs = runs), seconds, state)
  start <- file.path(dir, "start.m2")
  writeLines(edit(readLines(system.file("start.m2", package = "conch"))), start)
  writeLines(typed, file.path(dir, "typed"))
  problems <- file.path(dir, "problems")
  res <- processx::run(
    shell_path("macaulay2"), c("-q", "--silent", "--no-debug", "-e", paste("load", m2_quote(start))),
    stdin = file.path(dir, "typed"), timeout = 60, stderr_to_stdout = TRUE,
    env = c("current", CONCH_STATE = state, CONCH_PROBLEMS = problems, CONCH_WIDTH = "", CONCH_PROMPT = "", env)
  )
  list(out = res$stdout, problems = if (file.exists(problems)) readLines(problems))
}

test_that("code that takes far longer than it did stops, and the console still opens", {
  skip_if_no_m2()
  runs <- list(
    list(lines = "a = 1", ok = TRUE, seconds = 0),
    list(lines = c("", "  b = 2;", "while true do 1"), ok = TRUE, seconds = 0),
    list(lines = "c = 3", ok = TRUE, seconds = 0)
  )
  res <- start_m2(runs, "(a, b, c)", seconds = 2)
  expect_equal(m2_said(res$out, "(a, b, c)")[1], "o4 = (1, 2, c)")
  expect_equal(res$problems, paste(
    "the session's code took more than 2 seconds to run again,",
    "so what it does from this line on is missing: b = 2;"
  ))
})

test_that("an M2 without `except` copies a session too, but can't quote an error", {
  skip_if_no_m2()
  runs <- list(
    list(lines = c("a = 1", "error \"why\""), ok = TRUE, seconds = 0),
    list(lines = "b = 2", ok = TRUE, seconds = 0)
  )
  # (older ones, such as 1.25.11, don't have it)
  has_except <- grepl("= 7\n", start_m2(list(), "try error \"x\" except e do 7")$out, fixed = TRUE)
  expect_match(start_m2(runs, "a")$problems, paste0(
    "wasn't there before", if (has_except) ", \"why\",", " in the code that starts: a = 1$"
  ))
  res <- start_m2(runs, "(a, b)", edit = function(x) sub("except err", "exept err", x))
  expect_equal(m2_said(res$out, "(a, b)")[1], "o4 = (1, 2)")
  expect_match(res$problems, "wasn't there before in the code that starts: a = 1$")
})

test_that("the prompt has the shells' color, and output the terminal's width", {
  skip_if_no_m2()
  color <- "\033[38;2;90;86;224m"
  res <- start_m2(list(), c("f = (a,", " b) -> a", "0..30"), env = c(CONCH_PROMPT = color, CONCH_WIDTH = "40"))
  prompt <- function(n) paste0("\001", color, "\002i", n, " : \001\033[0m\002")
  expect_match(res$out, paste0("\033[3J", prompt(1), "f = (a,\n      b) -> a\n"), fixed = TRUE)
  expect_match(res$out, paste0("\n\n", prompt(2), "0..30\n"), fixed = TRUE)
  expect_lte(max(nchar(split_lines(sub(".*0[.][.]30", "", res$out)))), 40)
  # `restart` starts M2 over, as it does in a terminal, and copies nothing
  runs <- list(list(lines = "a = 1", ok = TRUE, seconds = 0))
  res <- start_m2(runs, c("a", "restart"))
  expect_match(res$out, "i2 : a\n\no2 = 1\n\ni3 : restart\n\ni1 : ", fixed = TRUE)
  expect_length(gregexpr("\033[3J", res$out, fixed = TRUE)[[1]], 1)
})

test_that("on Windows, the recording starts M2 in WSL, with Linux's names for conch's files", {
  # (names only)
  local_mocked_bindings(
    is_windows = function() TRUE, shell_path = function(shell, ...) if (shell == "bash") "bash" else "/usr/bin/M2",
    wsl_path = function(path, program) paste0("/mnt/", path), find_program = function(path) path
  )
  dir <- withr::local_tempdir()
  start <- macaulay2_start("none", dir)
  code <- readLines(start$file)
  expect_match(code, "CONCH_STATE='/mnt/.*/state' CONCH_PROBLEMS='/mnt/.*/problems'", all = FALSE)
  expect_match(code, "WSLENV=.*CONCH_STATE.*MSYS_NO_PATHCONV=1", all = FALSE)
  expect_match(code[length(code)], "'--exec' '/usr/bin/M2' '-q' '--silent' '--no-debug' '-e' 'try load \"/mnt/")
})

# ---- with a real vhs ----

test_that("VHS records a copy of a Macaulay2 session, as wide as the terminal", {
  skip_if_no_vhs()
  local_fresh_sessions("macaulay2")
  local_format("html")
  # (more output than fits on a screen, some of it with a ^, as VHS waits)
  macaulay2_run(c("R = QQ[x, y];", "I = ideal(x^2, y);", "for i to 200 do print toString (x^i)"), intern = TRUE)
  dir <- withr::local_tempdir()
  text <- record_text_of(
    c("Set Width 900", "Set FontSize 30", type_lines("I_1", "printWidth < 70"), "Sleep 1s"),
    "demo, shell='macaulay2'", dir
  )
  expect_match(text, "(^|\n)i4 : I_1\n\no4 = y\n\no4 : R\n\ni5 : printWidth < 70\n\no5 = true\n\ni6 :")
  expect_no_match(text, "conch|toString|banner|version")
  expect_gt(file.size(file.path(dir, "figure/demo-1.mp4")), 1000)
})
