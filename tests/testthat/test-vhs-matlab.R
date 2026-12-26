# A stand-in for matlab, a shell script that plays both of its parts. As a
# session it answers conch's runs (see test-matlab.R), and for conch_save
# notes what it was asked. As the console it prints a greeting, clears the
# screen as conch_console does, and echoes what's typed.
fake_matlab_console <- r"---(#!/bin/bash
here=$(cd "$(dirname "$0")" && pwd)
if [[ -n $CONCH_TOKEN ]]; then
  printf 'banner\n\n%s:ready\n' "$CONCH_TOKEN"
  while read -r line; do
    tok=$(printf '%s\n' "$line" | sed -n "s/.*conch_run('[^']*', '\([^']*\)'.*/\1/p")
    file=$(printf '%s\n' "$line" | sed -n "s/.*conch_run('\([^']*\)'.*/\1/p")
    cat "$file" >>"$here/ran-in-session"
    status=0 said=
    if grep -q conch_save "$file"; then
      if [[ -e $here/fail ]]; then said='Error: disk full'; status=1; fi
      folder=$(sed "s/^conch_save('\(.*\)')$/\1/; s/''/'/g" "$file")
      : >"$folder/setup.mat"
      if [[ -e $here/problems ]]; then cp "$here/problems" "$folder/problems"; fi
    fi
    printf '>> \n%s:starts:1\n%s\n%s:1:0\n\n%s:end:%s\n>> ' "$tok" "$said" "$tok" "$tok" "$status"
  done
  exit
fi
printf '%s\n' "$@" >"$here/args"
env >"$here/env"
ls "$CONCH_STATE" >"$here/state"
printf '\n      < M A T L A B (R) >\n\nTo get started, type doc.\n \n'
printf '\033[r\033[H\033[2J\033[3J>> '
while IFS= read -r line; do printf '%s\n>> ' "$line"; done
)---"

local_matlab_console <- function(env = parent.frame()) {
  skip_on_os("windows")
  dir <- normalizePath(withr::local_tempdir(.local_envir = env))
  path <- file.path(dir, "matlab")
  writeLines(fake_matlab_console, path)
  Sys.chmod(path, "755")
  withr::local_options(conch.matlab = path, .local_envir = env)
  withr::defer(for (s in c("vhs-a", "vhs 'b'")) matlab_restart(s), envir = env)
  read <- function(name) {
    file <- file.path(dir, name)
    if (file.exists(file)) readLines(file, warn = FALSE) else character()
  }
  list(dir = dir, read = read, var = function(name) {
    x <- read("env")
    sub("^[^=]*=", "", x[startsWith(x, paste0(name, "="))])
  })
}

test_that("with shell: matlab, a recording starts from a copy of the session", {
  local_fresh_sessions("bash")
  vhs <- local_fake_vhs()
  matlab <- local_matlab_console()
  withr::local_envvar(NO_COLOR = "1")
  matlab_run("x = 1;", session = "vhs-a")
  knit_text(tape_chunk(type_lines("x"), options = "shell='matlab', session='vhs-a'"))
  expect_match(matlab$read("ran-in-session"), "^conch_save\\('/.*conch-vhs[^/]*'\\)$", all = FALSE)
  expect_true("Set Shell bash" %in% vhs$tape())
  expect_true("Wait+Screen@300s /^[^^]*[^^\\s][^^]*$/" %in% vhs$tape())
  # the recording starts at the prompt
  expect_equal(vhs$ran()[1], ">> x")
  expect_equal(matlab$read("args")[1:3], c("-nodisplay", "-nosplash", "-r"))
  expect_match(matlab$read("args")[4], "^try, addpath\\(getenv\\('CONCH_MATLAB'\\)\\); conch_console;")
  expect_no_match(matlab$read("args")[4], "\\", fixed = TRUE)
  expect_true("setup.mat" %in% matlab$read("state"))
  expect_true(file.exists(file.path(matlab$var("CONCH_MATLAB"), "conch_console.m")))
  expect_length(matlab$var("NO_COLOR"), 0)
  expect_length(matlab$var("CONCH_PROMPT"), 0)
  # it leaves nothing behind
  expect_false(dir.exists(matlab$var("CONCH_STATE")))

  # a name with quotes, in the chunk's own words for the option
  matlab_run("y = 2;", session = "vhs 'b'")
  knit_text(tape_chunk("Set Shell matlab", type_lines("y"), options = "session=\"vhs 'b'\", colors=FALSE"))
  expect_equal(vhs$ran()[1], ">> y")
  expect_equal(matlab$var("NO_COLOR"), "1")
})

test_that("without a MATLAB session, the recording's MATLAB starts fresh", {
  local_fresh_sessions("bash")
  vhs <- local_fake_vhs()
  matlab <- local_matlab_console()
  folder <- normalizePath(withr::local_tempdir("it's here"))
  knit_text(tape_chunk(type_lines("1 + 1"), options = "shell='MATLAB', session='vhs-a'"), folder)
  expect_equal(vhs$ran()[1], ">> 1 + 1")
  expect_length(matlab$read("ran-in-session"), 0)
  expect_false("setup.mat" %in% matlab$read("state"))
  expect_equal(normalizePath(matlab$var("CONCH_WD")), folder)
  expect_false(is_live("matlab", "vhs-a"))
})

test_that("what MATLAB can't copy gives a warning, and a failed copy an error", {
  local_fresh_sessions("bash")
  vhs <- local_fake_vhs()
  matlab <- local_matlab_console()
  chunk <- tape_chunk(type_lines("x"), options = "shell='matlab', session='vhs-a', error=FALSE")
  matlab_run("x = 1;", session = "vhs-a")
  writeLines("the variable s, an onCleanup object", file.path(matlab$dir, "problems"))
  expect_warning(knit_text(chunk), "isn't a full copy:\nthe variable s, an onCleanup object")
  file.create(file.path(matlab$dir, "fail"))
  expect_error(knit_text(chunk), "couldn't copy the MATLAB session: matlab stopped at an error:\nError: disk full")
})

test_that("a ^ stays on a real screen until MATLAB is ready", {
  skip_on_os("windows")
  # (there's no terminal here, so say how big it is)
  dir <- withr::local_tempdir()
  local_matlab_console()
  lines <- readLines(matlab_start("vhs-a", dir)$file)
  at <- grep("^if ", lines)
  run <- function(size) {
    code <- c(paste0("size=", sh_quote(size)), lines[at + 0:2])
    processx::run("bash", c("-c", paste(code, collapse = "\n")))$stdout
  }
  expect_equal(run("12 60"), "\033[H\033[2J^\033[2;12r\033[2;1H")
  expect_equal(run(""), "")
})

# ---- with MATLAB ----

# What the session has, and lines for the copy to check it with. `sq` calls a
# helper, so the copy needs both files. (`ans` comes after `rand`, which sets it.)
matlab_setup <- c(
  "xs = [1 2 3]; who = 'mine'; setup = 'also mine'; state = {'a', \"b\"};",
  "S.name = 'h\u00e9'; S.list = {1, 'two'};",
  "m = containers.Map(); m2 = m; m('k') = 1;",
  "f = @(v) sq(v) + xs(1); large = zeros(1300, 1300); large(end) = 7;",
  "global g; g = 11; format long; rng(42); rand; ans = 5;",
  "warning('off', 'conch:quiet'); addpath(fullfile(tempdir, 'conch vhs dir'));",
  "guard = onCleanup(@() disp('cleaned'));",
  "function y = sq(x), y = helper(x) .* x; end",
  "function y = helper(x), y = x; end"
)
matlab_checks <- c(
  xs = "isequal(xs, [1 2 3])",
  clashing = "strcmp(who, 'mine') && strcmp(setup, 'also mine') && isequal(state, {'a', \"b\"})",
  struct = "isequal(S.name, char([104 233])) && isequal(S.list, {1, 'two'})",
  ans = "ans == 5",
  handles = "m == m2 && m2('k') == 1",
  functions = "f(3) == 10",
  large = "large(end) == 7 && numel(large) == 1300^2",
  global = "g == 11 && ismember('g', builtin('who', 'global'))",
  format = "strcmp(get(0, 'Format'), 'long')",
  random = "NEXT == rand",
  warnings = "strcmp(getfield(warning('query', 'conch:quiet'), 'state'), 'off')",
  path = "contains(path, 'conch vhs dir') && ~contains(path, fullfile('conch', 'matlab'))",
  clean = "~exist('conch_error', 'var') && ~exist('guard', 'var')"
)

test_that("MATLAB's console is a copy of the session, which stays as it was", {
  skip_if_no_matlab()
  local_fresh_sessions("bash")
  vhs <- local_fake_vhs()
  folder <- normalizePath(withr::local_tempdir())
  extra <- file.path(matlab_run("disp(tempdir)", intern = TRUE), "conch vhs dir")
  dir.create(extra, showWarnings = FALSE)
  withr::defer(unlink(extra, recursive = TRUE))
  withr::defer(matlab_run("clear all; clear global; format short; rng default; warning('on', 'conch:quiet'); rmpath(fullfile(tempdir, 'conch vhs dir'));"))
  matlab_run(c("clear all", paste0("cd('", folder, "')"), matlab_setup))
  # (without `disp`, the sum would be the session's `ans`)
  before <- matlab_run("builtin('who'), s = rng; disp(sum(double(s.State))), clear s", intern = TRUE)
  # (the random number that comes next, without taking it from the session)
  NEXT <- matlab_run("r = rng; fprintf('%.17g\\n', rand); rng(r); clear r", intern = TRUE)
  # (nothing here may have changed it before it's copied)
  expect_equal(matlab_run("fprintf('%d\\n', ans)", intern = TRUE), "5")
  checks <- sub("NEXT", NEXT, matlab_checks, fixed = TRUE)
  tape <- type_lines(sprintf("fprintf('%s=%%d\\n', %s);", names(checks), checks), "fprintf('%s\\n', pwd);")
  expect_warning(knit_text(tape_chunk(tape, options = "shell='matlab'")), "guard, an onCleanup object")
  out <- paste(vhs$ran(), collapse = "\n")
  for (name in names(checks)) expect_match(out, paste0(name, "=1"), fixed = TRUE, info = out)
  expect_match(out, folder, fixed = TRUE)
  expect_match(out, "^>> ")
  expect_no_match(out, "To get started|cleaned")
  expect_equal(matlab_run("builtin('who'), s = rng; disp(sum(double(s.State))), clear s", intern = TRUE), before)
})

test_that("VHS records MATLAB, from a clean prompt", {
  skip_if_no_vhs()
  skip_if_no_matlab()
  local_format("html")
  matlab_run("vhs_x = magic(3);")
  withr::defer(matlab_run("clear vhs_x"))
  tape <- c("Set Width 900", "Set Height 500", "Type \"vhs_x\"", "Enter", "Sleep 2s")
  text <- record_text_of(tape, "demo, shell='matlab'")
  expect_match(text, "(^|\n)>> vhs_x\n\nvhs_x =\n\n +8 +1 +6\n")
  expect_no_match(text, "To get started|MathWorks")
})
