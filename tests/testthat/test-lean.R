# The tests that need Lean run outside any Lake project, in fresh sessions.
local_lean <- function(env = parent.frame()) {
  withr::local_options(conch.lean.project = FALSE, .local_envir = env)
  local_fresh_sessions("lean", env)
}

# A stand-in for lean: a shell script, used for session "fake". It answers
# `--version` as a Lean too old for conch would, and logs where it started.
local_fake_lean <- function(script, env = parent.frame()) {
  skip_on_os("windows") # which can't run a shell script as a program
  dir <- withr::local_tempdir(.local_envir = env)
  path <- file.path(dir, "lean")
  writeLines(c(
    "#!/bin/sh",
    'if [ "$1" = "--version" ]; then echo "Lean (version 4.20.0, fake)"; exit 0; fi',
    'printf "%s\\n%s\\n%s\\n" "$PWD" "$CONCH_WD" "$*" > "$(dirname "$0")/log"',
    script
  ), path)
  Sys.chmod(path, "755")
  withr::local_options(conch.lean = path, .local_envir = env)
  withr::defer(lean_restart("fake"), envir = env)
  path
}

# A fake that answers every run as conch.lean would three commands, one per
# line, of which the second prints nothing.
fake_three_commands <- r"---(printf 'compiling\n\n%s:ready\n' "$CONCH_TOKEN"
while IFS="$(printf '\t')" read -r tok width goals file; do
  printf '\n%s:at:1\n\n%s:at:1\none %s\n\n%s:at:2\n\n%s:at:3\nthree\n\n%s:end:0\n' \
    "$tok" "$tok" "$width" "$tok" "$tok" "$tok"
done
)---"

test_that("lean4 is another name for the lean engine", {
  expect_identical(body(knitr::knit_engines$get("lean4")), body(eng_lean))
  expect_identical(knitr::cache_engines$get("lean4"), cache_lean)
})

test_that("lean_in() finds bin/lean in a folder such as ~/.elan", {
  dir <- normalizePath(withr::local_tempdir(), winslash = "/")
  dir.create(file.path(dir, "bin"))
  file.create(file.path(dir, "bin", "lean"))
  expect_equal(lean_in(dir), file.path(dir, "bin", "lean"))
  expect_equal(lean_in(file.path(dir, "bin", "lean")), file.path(dir, "bin", "lean"))
  expect_equal(lean_in(file.path(dir, "bin")), "")
  expect_equal(lean_in(file.path(dir, "nothing")), "")
  # lake comes from next to lean
  file.create(file.path(dir, "bin", "lake"))
  expect_equal(lake_for(file.path(dir, "bin", "lean")), file.path(dir, "bin", "lake"))
})

test_that("the Lake project is the nearest folder up with a lakefile, unless the option says", {
  dir <- normalizePath(withr::local_tempdir(), winslash = "/")
  project <- file.path(dir, "proj")
  inner <- file.path(project, "docs", "deep")
  dir.create(inner, recursive = TRUE)
  file.create(file.path(project, "lakefile.toml"))
  withr::local_options(conch.lean.project = NULL)
  expect_equal(lean_project(inner), project)
  expect_equal(lean_project(project), project)
  expect_null(lean_project(dir))
  file.create(file.path(dir, "lakefile.lean"))
  expect_equal(lean_project(inner), project)
  expect_equal(lean_project(dir), dir)
  withr::local_options(conch.lean.project = FALSE)
  expect_null(lean_project(inner))
  withr::local_options(conch.lean.project = project)
  expect_equal(lean_project(dir), project)
  withr::local_options(conch.lean.project = inner)
  expect_error(lean_project(dir), "has no lakefile.lean or lakefile.toml")
})

test_that("the output splits at the markers; rows that don't go forward join the piece before", {
  x <- "\nT:at:1\n\nT:at:1\n4\n\nT:at:3\n\nT:at:3\nboth\n\nT:at:9\nlate\n"
  expect_equal(lean_units(x, "T", 5), list(starts = c(1L, 3L), outputs = c("4\n", "both\nlate\n")))
  expect_equal(
    lean_units("\nT:at:1\nimport error\n", "T", 2),
    list(starts = 1L, outputs = "import error\n")
  )
  expect_equal(lean_units("crash\n", "T", 2), list(starts = 1L, outputs = "crash\n"))
})

test_that("a session starts when conch.lean says it's ready, in R's working folder", {
  fake <- local_fake_lean(fake_three_commands)
  withr::local_options(conch.lean.project = FALSE, width = 33)
  res <- run_lean(c("a", "b", "c"), session = "fake")
  expect_equal(res$starts, 1:3)
  expect_equal(res$units, c("one 33\n", "", "three\n"))
  expect_equal(res$done, 3L)
  expect_equal(res$status, 0L)
  log <- readLines(file.path(dirname(fake), "log"))
  expect_equal(normalizePath(log[1:2]), rep(normalizePath(getwd()), 2))
  expect_equal(log[3], paste("--run", system.file("lean", "conch.lean", package = "conch")))
  # results: hold
  res <- run_lean(c("a", "b", "c"), session = "fake", hold = TRUE)
  expect_equal(res$starts, 1L)
  expect_equal(res$units, "one 33\nthree\n")
})

test_that("in a Lake project, lake env starts Lean in the project's folder", {
  fake <- local_fake_lean(fake_three_commands)
  writeLines(c(
    "#!/bin/sh",
    'printf "%s\\n" "$*" > "$(dirname "$0")/lake-log"',
    "shift 2",
    'exec "$(dirname "$0")/lean" "$@"'
  ), file.path(dirname(fake), "lake"))
  Sys.chmod(file.path(dirname(fake), "lake"), "755")
  project <- normalizePath(withr::local_tempdir())
  file.create(file.path(project, "lakefile.lean"))
  dir.create(file.path(project, "doc"))
  withr::local_dir(file.path(project, "doc"))
  withr::local_options(conch.lean.project = NULL)
  expect_equal(lean_run("a", session = "fake", intern = TRUE), c("one 80", "three"))
  log <- readLines(file.path(dirname(fake), "log"))
  expect_equal(normalizePath(log[1:2]), c(project, file.path(project, "doc")))
  driver <- system.file("lean", "conch.lean", package = "conch")
  expect_equal(readLines(file.path(dirname(fake), "lake-log")), paste("env lean --run", driver))
})

test_that("a Lean that exits as it starts gets a clear error, naming its version", {
  local_fake_lean("echo 'conch.lean:12:3: error: unknown constant'; exit 3")
  withr::local_options(conch.lean.project = FALSE)
  err <- expect_error(lean_run("#eval 1", session = "fake"))
  expect_equal(conditionMessage(err), paste0(
    "Lean exited with status 3 as it started; conch needs Lean 4.25 or later, ",
    "and this is Lean (version 4.20.0, fake):\nconch.lean:12:3: error: unknown constant\n"
  ))
})

test_that("a run that times out, dies or breaks conch.lean loses the session", {
  local_fake_lean(r"---(printf '\n%s:ready\n' "$CONCH_TOKEN"
while IFS="$(printf '\t')" read -r tok width goals file; do
  case "$(cat "$file")" in
    hang) sleep 30 ;;
    die) printf '\n%s:at:1\npartial\n' "$tok"; exit 5 ;;
    break) printf '\n%s:at:1\nconch says no\n\n%s:end:4\n' "$tok" "$tok" ;;
  esac
done
)---")
  withr::local_options(conch.lean.project = FALSE)
  res <- run_lean("hang", session = "fake", timeout = 1)
  expect_equal(res$state, "timeout")
  expect_equal(lean_failure(res), paste(
    "lean didn't finish within 1 seconds, so conch killed the session;",
    "its definitions and other state are gone"
  ))
  expect_null(sessions$lean$fake)
  res <- run_lean("die", session = "fake")
  expect_equal(res$state, "died")
  expect_equal(res$units, "partial\n")
  expect_equal(res$done, 0L)
  expect_match(lean_failure(res), "exit status 5 (`IO.Process.exit`", fixed = TRUE)
  expect_null(sessions$lean$fake)
  res <- run_lean("break", session = "fake")
  expect_equal(res$state, "broken")
  expect_match(lean_failure(res), "conch's Lean driver failed")
  expect_error(lean_run("break", session = "fake"), "driver failed.*:\nconch says no")
})

test_that("definitions, #eval and #check carry over between calls", {
  local_lean()
  expect_equal(lean_run("def sq (n : Nat) := n * n", intern = TRUE), character())
  out <- lean_run(c("#eval sq 12", "#check sq"), intern = TRUE)
  expect_equal(out, c("144", "sq (n : Nat) : Nat"))
  res <- run_lean(c(
    "#eval sq 2", "", "-- a comment", "theorem sq_two : sq 2 = 4 := rfl", "#print axioms sq_two"
  ))
  # the blank line and comment go with the command after them
  expect_equal(res$starts, c(1L, 2L, 5L))
  expect_equal(res$units, c("4\n", "", "'sq_two' does not depend on any axioms\n"))
})

test_that("namespaces, sections, open, variable, set_option and notation carry over", {
  local_lean()
  lean_run(c(
    "namespace Foo", "def g := 10", "notation \"⟪\" x \"⟫\" => x + 100",
    "section S", "variable (k : Nat)", "def addk (n : Nat) := n + k"
  ))
  out <- lean_run(c("#eval g", "#eval ⟪1⟫", "#eval addk 1 2"), intern = TRUE)
  expect_equal(out, c("10", "101", "3"))
  lean_run("set_option pp.all true")
  expect_match(lean_run("#check 1 + 1", intern = TRUE)[1], "@HAdd.hAdd", fixed = TRUE)
  # (the option ends with the section)
  lean_run(c("end S", "end Foo"))
  expect_equal(lean_run("#check 1 + 1", intern = TRUE), "1 + 1 : Nat")
  expect_equal(lean_run(c("#eval Foo.g", "open Foo in", "#eval g"), intern = TRUE), c("10", "10"))
})

test_that("every command runs; an error makes the status 1 and names its line", {
  local_lean()
  out <- lean_run(c("#eval 1", "#eval nope", "#eval 3"), intern = TRUE)
  expect_equal(attr(out, "status"), 1L)
  expect_equal(as.vector(out), c(
    "1", "<stdin>:2:6: error(lean.unknownIdentifier): Unknown identifier `nope`", "3"
  ))
  expect_output(status <- lean_run("example : 2 + 2 = 5 := by decide"), "^<stdin>:1:26: error")
  expect_equal(status, 1L)
  # a warning isn't an error
  out <- lean_run("theorem later : 1 = 1 := sorry", intern = TRUE)
  expect_equal(as.vector(out), "<stdin>:1:8: warning: declaration uses `sorry`")
  expect_null(attr(out, "status"))
})

test_that("Lean recovers from a parse error; #exit ends the code", {
  local_lean()
  res <- run_lean(c("def bad :=", "def good := 3", "#eval good", "#exit", "#eval 99"))
  expect_equal(res$status, 1L)
  expect_equal(res$starts, 1:4)
  expect_match(res$units[1], "^<stdin>:1:10: error: unexpected token 'def'; expected term\n$")
  expect_equal(res$units[3], "3\n")
  expect_equal(res$units[4], "<stdin>:4:0: warning: using 'exit' to interrupt Lean\n")
})

test_that("imports load in the first run; a later run can't add any", {
  local_lean()
  out <- lean_run(
    c("import Lean", "open Lean in", "#eval toString (Name.mkSimple \"x\")"),
    intern = TRUE
  )
  expect_equal(as.vector(out), "\"x\"")
  out <- lean_run(c("import Lean.Elab", "#eval 1"), intern = TRUE)
  expect_equal(attr(out, "status"), 1L)
  expect_equal(as.vector(out), c(
    paste(
      "<stdin>:1:0: error: imports belong in the session's first lean chunk;",
      "to change them, restart the session"
    ),
    "1"
  ))
})

test_that("an import that fails leaves the next run to load the imports", {
  local_lean()
  out <- lean_run(c("import NoSuchModule", "#eval 1"), intern = TRUE)
  expect_equal(attr(out, "status"), 1L)
  expect_equal(out[1], "<stdin>:1:0: error: unknown module prefix 'NoSuchModule'")
  # (the code after the imports doesn't run)
  expect_false("1" %in% out)
  out <- lean_run(c("import Lean", "open Lean in", "#eval toString `x"), intern = TRUE)
  expect_equal(as.vector(out), "\"x\"")
})

test_that("what the code prints comes in order; it reads an empty stdin", {
  local_lean()
  out <- lean_run(c(
    "#eval IO.println \"a\" *> IO.eprintln \"b\"",
    "#eval show IO Nat from do let l ← (← IO.getStdin).getLine; return l.length",
    "#eval 3"
  ), intern = TRUE)
  expect_equal(as.vector(out), c("a", "b", "0", "3"))
})

test_that("the code runs in R's working folder", {
  local_lean()
  dir <- withr::local_tempdir()
  writeLines("from a file", file.path(dir, "data.txt"))
  withr::local_dir(dir)
  out <- lean_run(c(
    "#eval do IO.println (← IO.currentDir)",
    "#eval do IO.print (← IO.FS.readFile \"data.txt\")"
  ), intern = TRUE)
  expect_equal(normalizePath(out[1]), normalizePath(dir))
  expect_equal(out[2], "from a file")
})

test_that("messages wrap at R's width", {
  local_lean()
  withr::local_options(width = 40)
  out <- lean_run("#eval List.range 20", intern = TRUE)
  expect_equal(
    as.vector(out),
    c("[0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11,", " 12, 13, 14, 15, 16, 17, 18, 19]")
  )
  # unless the code sets format.width
  lean_run("set_option format.width 1000")
  expect_length(lean_run("#eval List.range 20", intern = TRUE), 1)
})

test_that("UTF-8 code and output come through", {
  local_lean()
  expect_equal(lean_run("#eval \"αβγ → ∀\"", intern = TRUE), "\"αβγ → ∀\"")
  expect_equal(lean_run(c("def π₂ := 2", "#eval π₂ + 1"), intern = TRUE), "3")
})

test_that("a timeout kills the session; IO.Process.exit ends it", {
  local_lean()
  lean_run("def x := 1")
  expect_error(lean_run("#eval IO.sleep 60000", timeout = 3), "didn't finish within 3 seconds")
  expect_null(sessions$lean$default)
  expect_error(lean_run("#eval (IO.Process.exit 7 : IO Unit)"), "ended with exit status 7")
  # the next call starts fresh
  out <- lean_run("#eval x", intern = TRUE)
  expect_match(out[1], "Unknown identifier `x`", fixed = TRUE)
})

test_that("sessions are independent", {
  local_lean()
  lean_run("def x := 1", session = "a")
  lean_run("def x := 2", session = "b")
  expect_equal(lean_run("#eval x", session = "a", intern = TRUE), "1")
  expect_equal(lean_run("#eval x", session = "b", intern = TRUE), "2")
})

test_that("goals show after each tactic line, and after a line that ends with by", {
  local_lean()
  code <- c(
    "theorem and_swap (p q : Prop) (hp : p) (hq : q) : q ∧ p := by",
    "  constructor",
    "  · exact hq",
    "  · exact hp",
    "example : 1 = 1 := by rfl"
  )
  res <- run_lean(code, opts = list(goals = TRUE))
  expect_equal(res$status, 0L)
  expect_equal(res$starts, 1:5)
  expect_equal(res$units, c(
    "p q : Prop\nhp : p\nhq : q\n⊢ q ∧ p\n",
    paste0(
      "case left\np q : Prop\nhp : p\nhq : q\n⊢ q\n\n",
      "case right\np q : Prop\nhp : p\nhq : q\n⊢ p\n"
    ),
    "no goals\n", "no goals\n", "no goals\n"
  ))
  # without goals, it's one piece per command, with nothing to show
  lean_restart()
  expect_equal(lean_run(code, intern = TRUE), character())
  withr::local_options(conch.lean.goals = TRUE)
  expect_equal(lean_run("example : 2 = 2 := by rfl", intern = TRUE), "no goals")
  expect_error(lean_run("#eval 1", goals = "yes"), "`goals` must be TRUE or FALSE")
})

test_that("with goals, a message shows after its line, before the goals", {
  local_lean()
  res <- run_lean(c(
    "example (p : Prop) : p ∧ True := by",
    "  constructor",
    "  · trivial",
    "  · trivial",
    "#eval 1"
  ), opts = list(goals = TRUE))
  expect_equal(res$status, 1L)
  expect_equal(res$starts, 1:5)
  expect_match(res$units[3], "^<stdin>:3:4: error: [^\n]*\n(.*\n)*\ncase left\np : Prop\n⊢ p\n$")
  expect_equal(res$units[5], "1\n")
})

test_that("a chunk with goals: true splits its proofs at the tactics", {
  local_lean()
  md <- knit_text(c(
    "```{lean, goals = TRUE}",
    "example (p : Prop) (hp : p) : p ∧ p := by",
    "  constructor <;> exact hp",
    "```"
  ))
  expect_match(md, paste0(
    "``` lean\nexample (p : Prop) (hp : p) : p ∧ p := by\n```\n\n",
    "```\n-- p : Prop\n-- hp : p\n-- ⊢ p ∧ p\n```\n\n",
    "``` lean\n  constructor <;> exact hp\n```\n\n```\n-- no goals\n```"
  ), fixed = TRUE)
})

test_that("lean chunks share one session, with output after each command", {
  local_lean()
  md <- knit_text(c(
    "```{lean}",
    "def sq (n : Nat) := n * n",
    "",
    "-- twelve squared",
    "#eval sq 12",
    "```",
    "",
    "```{lean4}",
    "#eval sq 3",
    "#check sq",
    "```"
  ))
  expect_match(md, "```\n-- 144\n```", fixed = TRUE)
  expect_match(md, "``` lean4\n#eval sq 3\n```\n\n```\n-- 9\n```", fixed = TRUE)
  expect_match(md, "-- sq (n : Nat) : Nat", fixed = TRUE)
  md <- knit_text(c("```{lean, comment = ''}", "#eval 1 + 1", "```"))
  expect_match(md, "```\n2\n```", fixed = TRUE)
})

test_that("results = 'hold' and echo = FALSE put the output in one piece", {
  local_lean()
  md <- knit_text(c("```{lean, results = 'hold'}", "#eval 1", "#eval 2", "```"))
  expect_match(md, "#eval 1\n#eval 2\n```\n\n```\n-- 1\n-- 2\n```", fixed = TRUE)
  md <- knit_text(c("```{lean, echo = FALSE}", "#eval 1", "#eval 2", "```"))
  expect_match(md, "```\n-- 1\n-- 2\n```", fixed = TRUE)
  expect_no_match(md, "#eval", fixed = TRUE)
})

test_that("an error stops the render unless error = TRUE, which runs the rest", {
  local_lean()
  expect_error(
    knit_text(c("```{lean, error = FALSE}", "#eval nope", "```")),
    "lean reported errors:\n<stdin>:1:6: error"
  )
  md <- knit_text(c("```{lean, error = TRUE}", "#eval nope", "#eval 2", "```"))
  expect_match(
    md, "-- <stdin>:1:6: error(lean.unknownIdentifier): Unknown identifier `nope`",
    fixed = TRUE
  )
  expect_match(md, "#eval 2\n```\n\n```\n-- 2\n```", fixed = TRUE)
})

test_that("a cached lean chunk still sets up the session for later chunks", {
  local_lean()
  dir <- withr::local_tempdir()
  doc <- c(
    "```{lean, cache = TRUE}", "def x := 41", "```", "",
    "```{lean}", "#eval x + 1", "```"
  )
  md1 <- knit_text(doc, dir)
  lean_restart(NULL)
  md2 <- knit_text(doc, dir)
  expect_match(md2, "-- 42", fixed = TRUE)
  expect_equal(md1, md2)
})

# Set CONCH_TEST_MATHLIB to a Lake project that requires Mathlib, with its
# compiled files downloaded (`lake exe cache get`), to run this.
test_that("a Lake project's packages import, such as Mathlib", {
  project <- Sys.getenv("CONCH_TEST_MATHLIB")
  skip_if(!nzchar(project), "CONCH_TEST_MATHLIB isn't set")
  skip_if_no_lean()
  withr::local_options(conch.lean.project = project)
  local_fresh_sessions("lean")
  out <- lean_run(c(
    "import Mathlib",
    "#check Real.pi",
    "example : (2 : ℝ) + 2 = 4 := by norm_num"
  ), intern = TRUE, timeout = 600)
  expect_equal(as.vector(out), "Real.pi : ℝ")
  out <- lean_run("example (a b : ℕ) : a + b = b + a := by ring", intern = TRUE)
  expect_equal(out, character())
})
