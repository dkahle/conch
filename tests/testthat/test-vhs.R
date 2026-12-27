test_that("a tape's settings are the lines before its first command", {
  tape <- split_tape(c(
    "# a demo", "Output demo.gif", "Output golden.txt", "Set FontSize 30", "", "Require htop",
    "Env A \"1\"", "Type \"Set x\"", "Enter"
  ))
  expect_equal(tape$head, c("# a demo", "Output golden.txt", "Set FontSize 30", "", "Require htop"))
  expect_equal(tape$body, c("Env A \"1\"", "Type \"Set x\"", "Enter"))
  theme <- c("Set Theme {", "  \"black\": \"#000000\",", "  \"red\": \"#ff0000\"", "}", "Set Width 900")
  expect_equal(split_tape(c(theme, "Enter")), list(head = theme, body = "Enter"))
  expect_equal(split_tape("Set Width 900")$body, character())
  # a tape it sources can hold settings, commands or both
  file <- withr::local_tempfile(fileext = ".tape", lines = c("Output x.gif", "Set Height 300", "Type \"a\""))
  tape <- split_tape(c("Set Width 900", sprintf("Source \"%s\"", file), "Enter"))
  expect_equal(tape, list(head = c("Set Width 900", "Set Height 300"), body = c("Type \"a\"", "Enter")))
})

test_that("what a tape says about its shell and variables is understood", {
  expect_null(tape_shell("Type \"Set Shell zsh\""))
  expect_equal(tape_shell(c("Set Shell bash", "  Set Shell \"zsh\" # mine")), "zsh")
  expect_equal(unlist(lapply(c("Env A \"1\"", "Env \"B\" '2'", "Type \"Env C 3\""), tape_env)), c("A", "B"))
  expect_true(starts_hidden(c("# first", "", "Hide")))
  expect_false(starts_hidden(c("Type \"Hide\"", "Hide")))
  expect_equal(tape_quote("a 'b'"), "\"a 'b'\"")
  expect_equal(tape_quote("a \"b\""), "`a \"b\"`")
  expect_error(tape_quote("\"`'"), "can't hold a string")
})

test_that("settings give way to later ones, and to the other way of saying the size", {
  expect_equal(drop_settings(revealjs_settings, "Set FontSize 20"), revealjs_settings[1:2])
  expect_equal(drop_settings(revealjs_settings, c("Set Columns 80", "Set Rows 24")), revealjs_settings[3])
  expect_equal(drop_settings(c("# mine", "Set Rows 9"), "Set Height 100"), "# mine")
  expect_length(drop_settings(NULL, "Set Height 100"), 0)
  withr::local_options(conch.vhs.settings = "Type \"x\"")
  expect_error(vhs_settings(), "only `Set` lines")
})

test_that("the format fits the document", {
  format <- function(to) {
    local_format(to)
    vhs_format()
  }
  expect_equal(format("html"), "mp4")
  expect_equal(format("revealjs"), "mp4")
  for (to in c("latex", "beamer", "typst")) expect_equal(format(to), "png", info = to)
  for (to in c("gfm", "docx", "pptx", "markdown", "epub")) expect_equal(format(to), "gif", info = to)
  expect_equal(vhs_format("webm"), "webm")
  expect_error(vhs_format("avi"), "must be one of mp4, webm, gif, png")
})

test_that("without vhs, the error says how to get it", {
  withr::local_options(conch.vhs = "/no/such/vhs")
  expect_error(vhs_path(), "can't find vhs at /no/such/vhs")
  expect_error(knit_text(tape_chunk("Enter", options = "error=FALSE")), "can't find vhs")
})

for (shell in c("bash", "zsh")) local({
  shell <- shell
  run <- switch(shell, bash = bash_run, zsh = zsh_run)

  test_that(paste("a recording starts as a copy of the", shell, "session, and leaves it alone"), {
    local_fresh_sessions(shell)
    vhs <- local_fake_vhs()
    folder <- normalizePath(withr::local_tempdir())
    run(c(
      paste("cd", sh_quote(folder)),
      "plain='a \"b\" $c'", "nl=$'one\\ntwo'", "export SHOWN='it'\\''s é'", "typeset -i n=3",
      "arr=(p 'q r')", "readonly fixed=1",
      "greet() { echo \"hi $1\"; }", "alias ll='echo long list'",
      switch(shell, bash = "shopt -s nullglob", zsh = "setopt null_glob"),
      # none of these belong in a terminal
      "set -e", "set -u", "PS1='mine '", "TERM=dumb"
    ))
    before <- run("echo $-; set; alias", intern = TRUE)
    lines <- c(
      "echo \"$plain|$nl|$n|${arr[*]}|$fixed\"", "printenv SHOWN", "greet you", "ll", "echo no-such*",
      "pwd", "echo \"[$-]\"", "echo \"TERM=$TERM PS1=$PS1\"", "false", "echo still here", "plain=changed", "cd /"
    )
    withr::local_envvar(TERM = "xterm")
    knit_text(tape_chunk(rbind(paste0("Type `", lines, "`"), "Enter")))
    out <- paste(vhs$ran(), collapse = "\n")
    expect_match(out, "a \"b\" $c|one\ntwo|3|p q r|1", fixed = TRUE)
    expect_match(out, "\nit's é\nhi you\nlong list\n\n", fixed = TRUE)
    expect_match(out, paste0("\n", folder, "\n"), fixed = TRUE)
    # (e and u are the errexit and nounset flags)
    expect_no_match(sub(".*\\[([^]]*)\\].*", "\\1", out), "[eu]")
    expect_match(out, "TERM=xterm PS1=> ", fixed = TRUE)
    expect_match(out, "still here", fixed = TRUE)

    # the session is as it was, but for what counts commands and time
    after <- run("echo $-; set; alias", intern = TRUE)
    own <- "^(BASH_|PIPESTATUS|_=|RANDOM|SECONDS|EPOCH|LINENO|ZSH_|TTYIDLE|status|pipestatus|\\?|'?[!*@#$-])"
    keep <- function(x) x[!grepl(own, x) & !grepl("conch", x)]
    expect_equal(keep(after), keep(before))
    expect_equal(run("pwd; echo $plain", intern = TRUE), c(folder, "a \"b\" $c"))
  })

  test_that(paste("a vhs chunk records", shell, "when that's the one with a session"), {
    local_fresh_sessions(shell)
    vhs <- local_fake_vhs()
    run("x=1", session = "mine")
    knit_text(tape_chunk("Type \"echo x=$x\"", "Enter", options = "session='mine'"))
    expect_true(paste("Set Shell", shell) %in% vhs$tape())
    expect_match(vhs$ran(), "x=1", all = FALSE)
    # another session by name, and the same name in no session at all
    knit_text(tape_chunk("Type \"echo x=$x\"", "Enter", options = sprintf("shell='%s'", shell)))
    expect_match(vhs$ran(), "x=$", all = FALSE)
  })

  test_that(paste("programs use color in a recording of", shell, "unless the chunk says not to"), {
    local_fresh_sessions(shell)
    vhs <- local_fake_vhs()
    withr::local_envvar(NO_COLOR = "1", COLORTERM = NA, CLICOLOR = NA, FORCE_COLOR = "1")
    show <- type_lines("echo \"[${NO_COLOR-no}|$COLORTERM|$CLICOLOR|${FORCE_COLOR-no}]\"", "alias")
    record <- function(options = "", tape = show) {
      knit_text(tape_chunk(tape, options = paste0("shell='", shell, "'", options)))
      paste(vhs$ran(), collapse = "\n")
    }
    # with and without a session to copy
    for (i in 1:2) {
      out <- record()
      expect_match(out, "[no|truecolor|1|1]", fixed = TRUE)
      expect_match(out, "grep='grep --color=auto'", fixed = TRUE)
      out <- record(", colors=FALSE")
      expect_match(out, "[1|||no]", fixed = TRUE)
      expect_no_match(out, "--color", fixed = TRUE)
      run("y=1")
    }
    # what the session and the tape say goes
    run(c("alias grep='grep -n'", "diff() { echo mine; }"))
    out <- record()
    expect_match(out, "grep='grep -n'", fixed = TRUE)
    expect_no_match(out, "(diff|grep)='(diff|grep) --color")
    expect_match(record(tape = c("Env NO_COLOR \"tape\"", show)), "[1|truecolor|1|1]", fixed = TRUE)
    run("export NO_COLOR=session")
    expect_match(record(), "[session|truecolor|1|1]", fixed = TRUE)
    withr::local_options(conch.colors = FALSE)
    expect_match(record(), "[session|||no]", fixed = TRUE)
    expect_error(record(", colors='red', error=FALSE"), "`colors` must be TRUE or FALSE")
  })
})

test_that("a recording starts as a copy of the fish session, and leaves it alone", {
  local_fresh_sessions("fish")
  vhs <- local_fake_vhs()
  folder <- normalizePath(withr::local_tempdir())
  fish_run(c(
    paste("cd", folder), "set plain 'a \"b\" $c \\\\'", "set lines one 'two", "three'", "set -g empty",
    "set -gx SHOWN \"it's é\"",
    "function greet --argument-names who", "  echo \"hi $who\"", "end",
    "alias ll 'echo long list'", "alias grep 'command grep -n'", "abbr -a gco git checkout",
    # none of these belong in a terminal
    "function fish_prompt; echo 'mine '; end", "set -gx TERM dumb"
  ))
  # (it does load some of fish's own functions, and umask's sets variables)
  state <- "set --names | string match -vr '^(last_pid$|__fish)'; abbr --show; functions greet ll grep; pwd"
  before <- fish_run(state, intern = TRUE)
  code <- c(
    "echo \"$plain|$lines[2]|$(count $lines)|$(count $empty)\"", "printenv SHOWN", "greet you", "ll", "echo x | grep x",
    "abbr --show", "pwd", "echo \"TERM=$TERM\"", "functions fish_prompt | string match -q '*mine*'; echo \"prompt $status\"",
    "set plain changed", "cd /"
  )
  code <- gsub("$(count $lines)|$(count $empty)\"", "\"(count $lines)'|'(count $empty)", code, fixed = TRUE)
  withr::local_envvar(TERM = "xterm")
  knit_text(tape_chunk(rbind(paste0("Type `", code, "`"), "Enter")))
  expect_true("Set Shell fish" %in% vhs$tape())
  expect_match(vhs$tape(), "^Type@1ms \" source '/.*' '\\^'\"$", all = FALSE)
  out <- paste(vhs$ran(), collapse = "\n")
  expect_match(out, "a \"b\" $c \\|two\nthree|2|0\nit's é\nhi you\nlong list\n1:x\n", fixed = TRUE)
  expect_match(out, "abbr -a -- gco 'git checkout'", fixed = TRUE)
  expect_match(out, paste0("\n", folder, "\nTERM=xterm\nprompt 1"), fixed = TRUE)
  expect_equal(vhs$messages(), "")

  # the session is as it was
  expect_equal(fish_run(state, intern = TRUE), before)
  expect_equal(fish_run("echo $plain", intern = TRUE), "a \"b\" $c \\")
})

test_that("a vhs chunk records fish when it says to, with a session to copy or without", {
  local_fresh_sessions("fish")
  vhs <- local_fake_vhs()
  withr::local_envvar(NO_COLOR = "1", COLORTERM = NA, CLICOLOR = NA, FORCE_COLOR = "1")
  record <- function(...) {
    tape <- type_lines("echo \"[$NO_COLOR|$COLORTERM|$CLICOLOR|$FORCE_COLOR|$x]\"")
    knit_text(tape_chunk(tape, options = paste(c("shell='fish'", ...), collapse = ", ")))
    paste(vhs$ran(), collapse = "\n")
  }
  expect_match(record(), "[|truecolor|1|1|]", fixed = TRUE)
  expect_match(record("colors=FALSE"), "[1||||]", fixed = TRUE)
  fish_run("set x 5")
  expect_match(record(), "[|truecolor|1|1|5]", fixed = TRUE)
  expect_match(record("colors=FALSE"), "[1||||5]", fixed = TRUE)
  expect_match(record("session='other'"), "[|truecolor|1|1|]", fixed = TRUE)
  fish_run("set -gx NO_COLOR session")
  expect_match(record(), "[session|truecolor|1|1|5]", fixed = TRUE)
})

test_that("a fish recording has fish's colors for what's typed, or the session's own", {
  local_fresh_sessions("fish")
  vhs <- local_fake_vhs()
  record <- function(options = "") {
    tape <- type_lines("echo \"[$fish_color_autosuggestion[1]|$fish_color_quote[1]]$fish_autosuggestion_enabled\"")
    knit_text(tape_chunk(tape, options = paste0("shell='fish'", options)))
    paste(vhs$ran(), collapse = "\n")
  }
  expect_match(record(), "[brblack|yellow]", fixed = TRUE)
  expect_match(record(", colors=FALSE"), "[|]", fixed = TRUE)
  # (and suggestions can be turned off)
  fish_run("set -g fish_color_quote magenta; set -g fish_autosuggestion_enabled 0")
  expect_match(record(), "[brblack|magenta]0", fixed = TRUE)
  # (they're only for the recording)
  expect_equal(fish_run("echo \"[$fish_color_autosuggestion]\"", intern = TRUE), "[]")
})

test_that("the tape conch writes has the settings first, then the hidden start", {
  local_fresh_sessions("bash")
  vhs <- local_fake_vhs()
  withr::local_options(conch.vhs.settings = c("Set Theme \"Dracula\"", "Set Width 500"))
  local_format("revealjs")
  bash_run("x=1; E=session; export E")
  knit_text(tape_chunk("Set Columns 60", "Output mine.gif", "Env E \"tape\"", "Type \"echo $E\"", "Enter"))
  tape <- vhs$tape()
  expect_equal(tape[1:8], c(
    "Set Height 800", "Set FontSize 38", "Set Theme \"Dracula\"", "Set Shell bash", "Set Columns 60",
    "Hide", tape[7], "Wait+Screen@30s /\\^/"
  ))
  expect_match(tape[7], "^Type@1ms \" [.] '/.*' '\\^'\"$")
  expect_equal(tail(tape, 4), c("Show", "Env E \"tape\"", "Type \"echo $E\"", "Enter"))
  # the tape's own Hide goes on from conch's
  knit_text(tape_chunk("Hide", "Type \"a\"", "Enter", "Show", "Type \"b\""))
  expect_equal(sum(vhs$tape() == "Show"), 1)
  # a setting that VHS would ignore
  expect_warning(knit_text(tape_chunk("Enter", "Set FontSize 9")), "ignores a setting .*Set FontSize 9")
})

test_that("a recording becomes a video, a GIF or a still, with its caption and size", {
  local_fresh_sessions("bash")
  vhs <- local_fake_vhs()
  local_format("html")
  dir <- withr::local_tempdir()
  out <- knit_text(tape_chunk("Enter", options = "demo, echo=FALSE"), dir)
  expect_match(out, "<video src=\"figure/demo-1.mp4\" autoplay loop controls muted playsinline style=\"max-width: 100%;\"></video>", fixed = TRUE)
  expect_true(file.exists(file.path(dir, "figure/demo-1.mp4")))
  expect_no_match(out, "Enter")

  opts <- "demo, fig.cap='A *caption*', fig.alt='Say \"hi\"', out.width='50%', fig.align='center', autoplay=FALSE, loop=FALSE"
  out <- knit_text(tape_chunk("Enter", options = opts))
  expect_match(out, "``` ?vhs\nEnter\n```")
  expect_match(out, "<figure class=\"figure\" style=\"text-align: center;\">", fixed = TRUE)
  expect_match(out, "\n\nA *caption*\n\n", fixed = TRUE)
  expect_match(out, "<video src=\"figure/demo-1.mp4\" controls muted playsinline aria-label=\"Say &quot;hi&quot;\" style=\"max-width: 100%; width: 50%;\"></video>", fixed = TRUE)

  # (knitr's own out.width, for a plot at fig.retina 2, doesn't count)
  expect_match(knit_text(tape_chunk("Enter", options = "fig.retina=2")), "style=\"max-width: 100%;\"", fixed = TRUE)

  local_format("revealjs", quarto = TRUE)
  out <- knit_text(tape_chunk("Enter", options = "fig-demo, fig.cap='Cap', format='webm'"))
  expect_match(out, "\n\n```{=html}\n<video src=\"figure/fig-demo-1.webm\" data-autoplay muted", fixed = TRUE)
  # (Quarto adds the caption, and makes it a figure)
  expect_no_match(out, "Cap")
  expect_match(knit_text(tape_chunk("Enter", options = "demo, fig.cap='Cap'")), "\n\nCap\n\n", fixed = TRUE)

  local_format("latex")
  expect_match(knit_text(tape_chunk("Enter", options = "demo")), "figure/demo-1.png", fixed = TRUE)
  expect_match(tail(vhs$tape(), 2)[1], "^Screenshot \"/.*recording[.]png\"$")
  local_format("gfm")
  expect_match(knit_text(tape_chunk("Enter", options = "demo")), "figure/demo-1.gif", fixed = TRUE)
})

test_that("eval, include and results = 'hide' work as for other chunks", {
  local_fresh_sessions("bash")
  vhs <- local_fake_vhs()
  local_format("html")
  out <- knit_text(tape_chunk("Enter", options = "eval=FALSE"))
  expect_match(out, "Enter")
  expect_no_match(out, "<video")
  expect_length(vhs$calls(), 0)
  dir <- withr::local_tempdir()
  expect_no_match(knit_text(tape_chunk("Enter", options = "demo, include=FALSE"), dir), "<video|Enter")
  expect_true(file.exists(file.path(dir, "figure/demo-1.mp4")))
  out <- knit_text(tape_chunk("Enter", options = "results='hide'"))
  expect_match(out, "Enter")
  expect_no_match(out, "<video")
})

test_that("errors name the tape's own lines, and error = TRUE shows them", {
  local_fresh_sessions("bash")
  vhs <- local_fake_vhs()
  bash_run("x=1")
  bad <- c("Set FontSize 20", "Type \"a\"", "Bogus")
  expect_error(
    knit_text(tape_chunk(bad, options = "error=FALSE")),
    "vhs can't read the tape:\n  3 │ Bogus\n      ^^^^^ Invalid command: Bogus",
    fixed = TRUE
  )
  out <- knit_text(tape_chunk(bad, options = "error=TRUE"))
  expect_match(out, "## Error: vhs can't read the tape:\n##   3 │ Bogus", fixed = TRUE)
  expect_error(knit_text(tape_chunk("Type \"Fail\"", options = "error=FALSE")), "couldn't record the tape:\ncould not do it$")
  expect_error(knit_text(tape_chunk("Set Width 9", options = "error=FALSE")), "nothing to record")
  expect_error(knit_text(tape_chunk("Set Shell no-such", "Enter", options = "error=FALSE")), "can't find the shell no-such")
  expect_error(knit_text(tape_chunk("Type \"Hang\"", options = "error=FALSE, timeout=1")), "didn't finish within 1 seconds")
  # the session is still there
  expect_equal(bash_run("echo $x", intern = TRUE), "1")
})

test_that("a cached recording isn't made again until the tape changes", {
  local_fresh_sessions("bash")
  vhs <- local_fake_vhs()
  local_format("html")
  dir <- withr::local_tempdir()
  recordings <- function() sum(!grepl("^validate", vhs$calls()))
  first <- knit_text(tape_chunk("Enter", options = "demo, cache=TRUE"), dir)
  expect_equal(knit_text(tape_chunk("Enter", options = "demo, cache=TRUE"), dir), first)
  expect_equal(recordings(), 1)
  knit_text(tape_chunk("Enter 2", options = "demo, cache=TRUE"), dir)
  expect_equal(recordings(), 2)
  # nor unless its file is gone
  unlink(file.path(dir, "figure"), recursive = TRUE)
  knit_text(tape_chunk("Enter 2", options = "demo, cache=TRUE"), dir)
  expect_true(file.exists(file.path(dir, "figure/demo-1.mp4")))
  expect_equal(recordings(), 3)
})

# Render the example deck in Quarto, with the `vhs` that comes first on the
# PATH there; return the HTML.
render_deck <- function(dir, vhs) {
  withr::local_dir(dir)
  withr::local_path(dirname(vhs))
  out <- suppressWarnings(system2("quarto", c("render", "vhs.qmd"), stdout = TRUE, stderr = TRUE))
  expect_null(attr(out, "status"), info = paste(out, collapse = "\n"))
  html <- paste(readLines("vhs.html", encoding = "UTF-8", warn = FALSE), collapse = "\n")
  gsub("&nbsp;", " ", gsub("=\"\"", "", html, fixed = TRUE), fixed = TRUE)
}

expect_deck <- function(html, dir) {
  expect_match(html, "<video src=\"vhs_files/figure-revealjs/hello-1.mp4\" data-autoplay muted", fixed = TRUE)
  expect_length(gregexpr("<div id=\"fig-rainbow\"", html)[[1]], 1)
  expect_match(html, "<figcaption[^>]*>\\s*Figure 1: The document.s own function, in a terminal[.]")
  expect_match(html, "<a href=\"#/fig-rainbow\"[^>]*>Figure 1</a> is a figure")
  expect_match(html, "fig-rainbow-1.mp4\"[^>]*width: 80%")
  expect_match(html, "<img [^>]*src=\"vhs_files/figure-revealjs/still-1.png\"")
  files <- c("hello-1.mp4", "fig-rainbow-1.mp4", "console-1.mp4", "still-1.png")
  expect_true(all(file.exists(file.path(dir, "vhs_files", "figure-revealjs", files))))
}

test_that("the example deck renders with Quarto, and records nothing twice with cache: true", {
  skip_if_no_shell("bash")
  skip_if_no_quarto()
  vhs <- local_fake_vhs()
  dir <- withr::local_tempdir()
  file.copy(system.file("examples", "vhs.qmd", package = "conch"), dir)
  recordings <- function() sum(!grepl("^validate", vhs$calls()))
  expect_deck(render_deck(dir, file.path(vhs$dir, "vhs")), dir)
  expect_equal(recordings(), 4)
  # (the last one, with the document's function)
  expect_match(vhs$ran(), "\033[32mstill", fixed = TRUE, all = FALSE)
  expect_deck(render_deck(dir, file.path(vhs$dir, "vhs")), dir)
  expect_equal(recordings(), 4)
})

test_that("conch never lets vhs publish", {
  withr::local_envvar(VHS_PUBLISH = "true")
  res <- run_vhs(unname(Sys.which(if (is_windows()) "cmd" else "sh")), if (is_windows()) {
    c("/c", "echo %VHS_PUBLISH%")
  } else {
    c("-c", "echo $VHS_PUBLISH")
  })
  expect_match(res$stdout, "^false")
})

# ---- with a real vhs ----

for (shell in c("bash", "zsh", "fish")) local({
  shell <- shell
  run <- switch(shell, bash = bash_run, zsh = zsh_run, fish = fish_run)

  test_that(paste("VHS records a copy of a", shell, "session, without showing how"), {
    skip_if_no_vhs()
    local_fresh_sessions(shell)
    local_format("html")
    withr::local_options(conch.vhs.settings = c("Set Width 900", "Set Height 400"))
    run(if (shell == "fish") {
      c("cd /usr", "set name conch", "function greet; echo hello from $argv; end", "alias hi 'greet $name'")
    } else {
      c("cd /usr", "name=conch", "greet() { echo \"hello from $1\"; }", "alias hi='greet $name'")
    })
    dir <- withr::local_tempdir()
    text <- record_text_of(c("Type \"hi\"", "Enter", "Sleep 1s", "Type \"pwd\"", "Enter", "Sleep 1s"), "demo", dir)
    expect_match(text, "> hi\nhello from conch\n> pwd\n/usr", fixed = TRUE)
    expect_no_match(text, "conch-vhs")
    expect_gt(file.size(file.path(dir, "figure/demo-1.mp4")), 1000)
    expect_equal(run("pwd", intern = TRUE), "/usr")
  })
})

test_that("VHS makes each format, a still included", {
  skip_if_no_vhs()
  local_fresh_sessions("bash")
  local_format("html")
  bash_run("x=1")
  starts <- list(gif = charToRaw("GIF8"), png = as.raw(c(0x89, 0x50, 0x4e, 0x47)), webm = as.raw(c(0x1a, 0x45, 0xdf, 0xa3)))
  for (format in names(starts)) {
    dir <- withr::local_tempdir()
    knit_text(tape_chunk("Type \"a\"", "Sleep 200ms", options = sprintf("demo, format='%s'", format)), dir)
    expect_equal(readBin(file.path(dir, paste0("figure/demo-1.", format)), "raw", 4), starts[[format]], info = format)
  }
})

test_that("VHS's own messages about a tape name its lines", {
  # (this takes neither a terminal nor ffmpeg)
  skip_if(inherits(try(vhs_path(), silent = TRUE), "try-error"), "no vhs")
  local_fresh_sessions("bash")
  bash_run("x=1")
  expect_error(
    knit_text(tape_chunk("Set FontSize 20", "Enter", "Sleep", options = "error=FALSE")),
    "vhs can't read the tape:\n *3 │ Sleep\n *\\^+ Expected time after Sleep$"
  )
})

test_that("the example deck renders with Quarto and VHS", {
  skip_if_no_vhs()
  skip_if_no_quarto()
  dir <- withr::local_tempdir()
  file.copy(system.file("examples", "vhs.qmd", package = "conch"), dir)
  expect_deck(render_deck(dir, vhs_path()), dir)
})
