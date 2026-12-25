# A stand-in for a Wolfram kernel: a session echoes the code it's given and
# writes down its state when asked, and the console it starts for a recording
# says whether it found that state. What the real kernel makes of state.wl and
# start.wl is for the tests at the end.
fake_wolfram <- r"---(#!/bin/bash
here=$(cd "$(dirname "$0")" && pwd)
echo "$*" >>"$here/calls"
tick='`'
case "$*" in
  *'conch: a kernel'*)
    if [[ -e $here/full ]]; then echo 'Mathematica cannot find a valid password.'; exit 1; fi
    echo 'conch: a kernel' ;;
  '-noinit -noprompt')
    while IFS= read -r line; do
      if [[ $line =~ run\[\"([^\"]*)\",\ \"([^\"]*)\" ]]; then
        printf '\n%s:starts:1\n' "${BASH_REMATCH[2]}"
        cat "${BASH_REMATCH[1]}"
        printf '\n%s:1:0\n\n%s:end:0\n' "${BASH_REMATCH[2]}" "${BASH_REMATCH[2]}"
      elif [[ $line =~ save\[\"([^\"]*)\",\ \"([^\"]*)\" ]]; then
        echo "$line" >"$here/save"
        if [[ -e $here/crash ]]; then echo 'out of memory'; exit 1; fi
        echo "$here/WolframKernel" >"${BASH_REMATCH[1]}/kernel"
        echo state >"${BASH_REMATCH[1]}/setup.mx"
        printf '\n%s:end:%s\n' "${BASH_REMATCH[2]}" "$(cat "$here/status" 2>/dev/null || echo 0)"
      fi
    done ;;
  '-noinit -run '*)
    echo 'Wolfram 15.0.0 Kernel'
    [[ -e $here/problem ]] && cp "$here/problem" "$CONCH_STATE/problems"
    printf '\033[H\033[2J\033[3J\nIn[1]:= '
    found=$(cat "$CONCH_STATE/setup.mx" 2>/dev/null || echo new)
    while IFS= read -r line; do echo "$found|$PWD|$line"; done ;;
esac
)---"

local_fake_wolfram <- function(env = parent.frame()) {
  skip_on_os("windows")
  dir <- normalizePath(withr::local_tempdir(.local_envir = env))
  path <- file.path(dir, "WolframKernel")
  writeLines(fake_wolfram, path)
  Sys.chmod(path, "755")
  withr::local_options(conch.mathematica = path, .local_envir = env)
  old <- the$checked_kernels
  withr::defer(the$checked_kernels <- old, envir = env)
  the$checked_kernels <- NULL
  list(
    dir = dir, says = function(name, text = "") writeLines(text, file.path(dir, name)),
    calls = function() readLines(file.path(dir, "calls")), save = function() readLines(file.path(dir, "save"))
  )
}

wolfram_chunk <- function(..., options = "shell='mathematica'") tape_chunk(type_lines(...), options = options)

test_that("shell: mathematica records a kernel of its own, with the session's state", {
  local_fresh_sessions("bash")
  kernel <- local_fake_wolfram()
  vhs <- local_fake_vhs()
  # no session: a new console, and none started to copy
  folder <- normalizePath(withr::local_tempdir())
  knit_text(wolfram_chunk("x^2"), folder)
  expect_equal(vhs$ran(), c("", paste0("In[1]:= new|", folder, "|x^2")))
  expect_false(is_live("mathematica", "default"))
  expect_true(all(c("Set Shell bash", "Wait+Screen@120s /^[^^]*[^^\\s][^^]*$/") %in% vhs$tape()))

  mathematica_run("x = 5")
  mathematica_run("y = 6", session = "it's")
  for (options in c("shell='mathematica'", "shell='Wolfram'", "shell='wolfram', session='it\\'s'")) {
    knit_text(wolfram_chunk("x^2", options = options))
    expect_match(vhs$ran(), "In[1]:= state|", fixed = TRUE, all = FALSE)
  }
  # state.wl is read where the session's variables can't get in its way
  expect_match(kernel$save(), "^Block\\[\\{\\$Context = \"Conch`Private`\", \\$ContextPath = \\{\"System`\"\\}\\}, Get\\[\"/.*/state[.]wl\"\\]\\]; Conch`Private`save\\[")
  knit_text(wolfram_chunk("x^2", options = "shell='wolfram', session='none'"))
  expect_match(vhs$ran(), "In[1]:= new|", fixed = TRUE, all = FALSE)
  knit_text(tape_chunk("Set Shell mathematica", type_lines("x^2")))
  expect_match(vhs$ran(), "In[1]:= state|", fixed = TRUE, all = FALSE)
  # the sessions go on, and starting a kernel was only tried when there were more
  expect_equal(mathematica_run("z", intern = TRUE), "z")
  expect_equal(mathematica_run("z", session = "it's", intern = TRUE), "z")
  expect_equal(sum(grepl("conch: a kernel", kernel$calls())), 2)
})

test_that("a kernel that can't start says so, before the recording", {
  local_fresh_sessions("bash")
  kernel <- local_fake_wolfram()
  vhs <- local_fake_vhs()
  mathematica_run("x = 5")
  mathematica_run("x = 5", session = "other")
  kernel$says("full")
  expect_error(
    knit_text(wolfram_chunk("x", options = "shell='mathematica', error=FALSE")),
    paste0(
      "can't start a Wolfram kernel for the recording, next to the document's own (default, other). ",
      "A license often allows only two at a time, notebooks included; `mathematica_restart()` ends a session:\n",
      "Mathematica cannot find a valid password."
    ),
    fixed = TRUE
  )
  expect_false(any(grepl("-o ", vhs$calls())))
  # it's asked again after that, since a session may have ended
  unlink(file.path(kernel$dir, "full"))
  mathematica_restart("other")
  knit_text(wolfram_chunk("x", options = "shell='mathematica', error=FALSE"))
  expect_match(vhs$ran(), "In[1]:= state|", fixed = TRUE, all = FALSE)
})

test_that("what can't be copied from a session gives a warning or an error", {
  local_fresh_sessions("bash")
  kernel <- local_fake_wolfram()
  vhs <- local_fake_vhs()
  mathematica_run("x = 5")
  kernel$says("problem", c("couldn't load the package Gone`", "changes to the built-in Sin aren't copied"))
  expect_warning(
    knit_text(wolfram_chunk("x")),
    "isn't a full copy:\ncouldn't load the package Gone`\nchanges to the built-in Sin aren't copied",
    fixed = TRUE
  )
  kernel$says("status", "2")
  expect_error(knit_text(wolfram_chunk("x", options = "shell='mathematica', error=FALSE")), "couldn't copy the mathematica session")
  expect_true(is_live("mathematica", "default"))
  kernel$says("crash")
  expect_error(
    knit_text(wolfram_chunk("x", options = "shell='mathematica', error=FALSE")),
    "couldn't copy the mathematica session:\nout of memory", fixed = TRUE
  )
  expect_false(is_live("mathematica", "default"))
})

# ---- with a real kernel ----

# What a recording's console prints for some code, over a pipe instead of a
# terminal: a list, by name.
in_console <- function(code, session = "default") {
  dir <- withr::local_tempdir()
  start <- mathematica_start(session, dir)
  input <- file.path(dir, "input")
  write_code(sprintf("WriteString[\"stdout\", \"\\n<%s>\", ToString[%s, InputForm], \"</>\\n\"];", names(code), code), input)
  res <- processx::run("bash", start$file, stdin = input, env = start$env, error_on_status = FALSE, timeout = 120)
  value <- function(name) {
    m <- regmatches(res$stdout, regexec(paste0("(?s)<", name, ">(.*?)</>"), res$stdout, perl = TRUE))[[1]]
    if (length(m)) m[2] else NA_character_
  }
  problems <- if (file.exists(start$problems)) readLines(start$problems, encoding = "UTF-8")
  list(out = res$stdout, values = vapply(names(code), value, ""), problems = problems)
}

test_that("a recording's kernel is a copy of the session, which doesn't change", {
  skip_if_no_wolfram()
  local_fresh_sessions("mathematica")
  folder <- normalizePath(withr::local_tempdir())
  run <- function(...) mathematica_run(c(...), intern = TRUE)
  run(
    sprintf("SetDirectory[%s];", wl_quote(folder)),
    "x = 5; f[n_] := n x; setup = \"mine\"; typed = 4; text = \"it's \\\"é\\\" ✓\";",
    "SetAttributes[g, Listable]; g /: g[a_] + g[b_] := h[a, b];",
    "Needs[\"HypothesisTesting`\"];",
    "BeginPackage[\"Mine`\"]; pub::usage = \"p\"; Begin[\"`Private`\"]; hidden = 10; pub[z_] := hidden z; End[]; EndPackage[];",
    "foo`bar`y = {1, 2};", "big = Range[10^6]; data = <|\"a\" -> SparseArray[{1 -> 2}], b -> Graph[{1 -> 2}]|>;",
    "SetOptions[Plot, PlotRange -> All]; $Assumptions = t > 0; SeedRandom[1];", "6 * 7"
  )
  before <- run("{%, $Line, Length[DownValues[In]], Length[DownValues[Out]], Names[\"Global`*\"], $ContextPath, $Context, BlockRandom[RandomReal[]]}")
  code <- c(
    # (first, as something like Graph may take random numbers of its own)
    random = "BlockRandom[RandomReal[]]",
    x = "x", f = "f[2]", names = "{setup, typed}", text = "ToCharacterCode[text]", up = "g[1] + g[2]", attributes = "Attributes[g]",
    package = "Head[MeanCI[{1., 2., 3.}]]", pub = "pub[3]", foo = "foo`bar`y", big = "Total[big]",
    data = "{Normal[data[\"a\"]], VertexCount[data[b]]}", options = "PlotRange /. Options[Plot]",
    assume = "Simplify[Sqrt[t^2]]", folder = "Directory[]",
    path = "$ContextPath", trace = "Names[\"Conch`Private`*\"]", line = "$Line"
  )
  there <- in_console(code)
  expect_null(there$problems)
  expect_equal(unname(there$values), c(
    run("InputForm[BlockRandom[RandomReal[]]]"), "5", "10", "{\"mine\", 4}", "{105, 116, 39, 115, 32, 34, 233, 34, 32, 10003}", "h[1, 2]", "{Listable}", "List", "30", "{1, 2}", "500000500000",
    "{{2}, 2}", "All", "t", wl_quote(folder),
    run("InputForm[$ContextPath]"), "{}", "18"
  ), info = there$out)
  expect_match(there$out, "\033\\[3J\\s*In\\[1\\]:= ")
  after <- run("{%%%%, $Line - 3, Length[DownValues[In]] - 3, Length[DownValues[Out]] - 3, Names[\"Global`*\"], $ContextPath, $Context, BlockRandom[RandomReal[]]}")
  expect_equal(after, before)
})

test_that("% is the document's last result, and a recording says what it can't copy", {
  skip_if_no_wolfram()
  local_fresh_sessions("mathematica")
  file <- withr::local_tempfile(lines = "a")
  mathematica_run(c(
    sprintf("s = OpenRead[%s];", wl_quote(file)), "Unprotect[Sin]; Sin[q] = 1; Protect[Sin];",
    "SeedRandom[1, Method -> \"MersenneTwister\"];", "x = 5;", "x^2 + 17"
  ), intern = TRUE)
  there <- in_console(c(last = "%", x = "x"))
  expect_equal(unname(there$values), c("42", "5"), info = there$out)
  expect_length(there$problems, 3)
  expect_match(there$problems[1], "^the variable s holds an open file")
  expect_equal(there$problems[2], "changes to the built-in Sin aren't copied")
  expect_match(there$problems[3], "^the random state, which only the document's kernel can go on from")
})

test_that("VHS records a copy of a Mathematica session, without showing how", {
  skip_if_no_wolfram()
  skip_if_no_vhs()
  local_fresh_sessions("mathematica")
  mathematica_run("f[n_] := n^2;", intern = TRUE)
  text <- record_text_of(
    c("Set Width 900", "Type \"f[12]\"", "Enter", "Wait+Screen@20s /Out/", "Type \"Range[40]\"", "Enter", "Sleep 1s"),
    "shell='mathematica'"
  )
  expect_match(text, "In\\[1\\]:= f\\[12\\]\\s+Out\\[1\\]= 144")
  expect_no_match(text, "Copyright|conch-vhs")
})
