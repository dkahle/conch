test_that("fish state carries over between calls", {
  local_fresh_sessions("fish")
  fish_run(c(
    "set x 5", "set list p 'q r'", "set -gx SHOWN yes",
    "function f; echo f:$argv[1]; end", "alias hi 'echo alias-ok'", "cd /"
  ))
  expect_equal(
    fish_run(c("echo $x", "f arg", "hi", "echo $list[2]", "printenv SHOWN", "pwd"), intern = TRUE),
    c("5", "f:arg", "alias-ok", "q r", "yes", "/")
  )
})

test_that("fish output comes back exactly, with the exit status", {
  local_fresh_sessions("fish")
  expect_equal(conch:::run_code("printf abc", "fish")$output, "abc")
  expect_equal(fish_run("printf '%s\\n' a '' b ''", intern = TRUE), c("a", "", "b", ""))
  out <- fish_run("echo partial; false", intern = TRUE)
  expect_equal(as.vector(out), "partial")
  expect_equal(attr(out, "status"), 1L)
  # code can't read the lines that conch sends
  expect_equal(fish_run(c("cat", "read -l line", "echo after"), intern = TRUE), "after")
  expect_equal(fish_run("echo 'é → 日本'", intern = TRUE), "é → 日本")
})

test_that("fish sessions are their own", {
  local_fresh_sessions("fish")
  fish_run("set v one")
  fish_run("set v two", session = "other")
  expect_equal(fish_run("echo $v", intern = TRUE), "one")
  fish_restart()
  expect_equal(fish_run("echo \"[$v]\"", intern = TRUE), "[]")
  expect_equal(fish_get("v", session = "other"), "two")
})

test_that("a fish session doesn't read or change the user's setup", {
  skip_if_no_shell("fish")
  home <- withr::local_tempdir()
  dir.create(file.path(home, "fish"))
  writeLines(c("set -g from_config yes", "echo noise"), file.path(home, "fish", "config.fish"))
  withr::local_envvar(XDG_CONFIG_HOME = home)
  local_fresh_sessions("fish")
  expect_equal(fish_run("echo \"[$from_config]\"; set -U kept 1; echo $kept", intern = TRUE), c("[]", "1"))
  fish_restart(NULL)
  expect_equal(fish_run("echo \"[$kept]\"", intern = TRUE), "[]")
  expect_equal(list.files(file.path(home, "fish")), "config.fish")
})

test_that("fish messages name fish and the code's own line numbers", {
  local_fresh_sessions("fish")
  out <- fish_run(c("echo one", "no_such_command_xyz"), intern = TRUE)
  expect_equal(out[1], "one")
  # (fish leaves this message to the system's command-not-found, if there is one,
  # as on Ubuntu)
  expect_match(
    out, "^(fish: Unknown command: no_such_command_xyz|no_such_command_xyz: command not found)$",
    all = FALSE
  )
  expect_match(out, "^fish \\(line 2\\):", all = FALSE)
  expect_equal(attr(out, "status"), 127L)
  # a function from an earlier call reports its own lines
  fish_run(c("", "function g", "  nope_inside_xyz", "end"))
  out <- fish_run(c("echo a", "echo b", "g x"), intern = TRUE)
  expect_match(out, "^fish \\(line 3\\):", all = FALSE)
  expect_match(out, "in function 'g' with arguments 'x'", all = FALSE)
  expect_match(out, "called on line 3$", all = FALSE)
  expect_no_match(out, "conch|session[.]fish")
})

test_that("conch's file isn't named when it's in the home folder, which fish writes as ~", {
  skip_on_os("windows")
  home <- normalizePath(withr::local_tempdir())
  withr::local_envvar(HOME = home, XDG_CONFIG_HOME = NA)
  tidy <- function(x) {
    the <- conch:::the
    assign("conch1a.fish", c(1L, NA, 2L, NA, 7L), envir = the$line_maps)
    withr::defer(rm("conch1a.fish", envir = the$line_maps))
    conch:::tidy_fish(x, file.path(home, "tmp", "conch1a.fish"), "conch1a")
  }
  for (dir in c("~/tmp", file.path(home, "tmp"))) {
    expect_equal(
      tidy(paste0(
        dir, "/conch1a.fish (line 5): \nboom\n^~~^\n",
        "in function 'f'\n\tcalled on line 3 of file ", dir, "/conch1a.fish\n",
        "from sourcing file ", dir, "/conch1a.fish\n\tcalled on line 1 of file ~/R/conch/session.fish\n"
      )),
      "fish (line 7): \nboom\n^~~^\nin function 'f'\n\tcalled on line 2\n"
    )
  }
})

test_that("a fish syntax error doesn't end the session, and nothing of the code runs", {
  local_fresh_sessions("fish")
  fish_run("set keep 1")
  for (code in list(c("set keep 2", "echo 'open"), c("set keep 2", "end"), c("set keep 2", "if true"))) {
    out <- fish_run(code, intern = TRUE)
    expect_gt(attr(out, "status"), 0)
    expect_match(out, "^fish \\(line 2\\):", all = FALSE)
    expect_no_match(out, "conch")
  }
  expect_equal(fish_run("echo $keep", intern = TRUE), "1")
})

test_that("`exit` ends only the code it's in, and `exec` the fish session", {
  local_fresh_sessions("fish")
  out <- fish_run(c("set x 1", "exit 4", "echo no"), intern = TRUE)
  expect_equal(as.vector(out), character())
  expect_equal(attr(out, "status"), 4L)
  expect_equal(fish_run("echo $x", intern = TRUE), "1")
  expect_error(fish_run("exec false"), "the fish session ended with exit status 1 \\(an `exec`")
  expect_equal(fish_run("echo \"[$x]\"", intern = TRUE), "[]")
})

test_that("a timeout kills the fish session and what it started", {
  skip_on_cran()
  local_fresh_sessions("fish")
  pidfile <- withr::local_tempfile()
  expect_error(
    fish_run(c(sprintf("sh -c 'echo $$ >\"%s\"; exec sleep 300'", pidfile)), timeout = 2),
    "finish within 2 seconds"
  )
  pid <- as.integer(readLines(pidfile))
  for (i in 1:20) if (tools::pskill(pid, 0)) Sys.sleep(0.1) else break
  expect_false(tools::pskill(pid, 0))
  expect_equal(fish_run("echo fresh", intern = TRUE), "fresh")
})

test_that("fish_trace shows the code's own commands but not conch's", {
  local_fresh_sessions("fish")
  md <- knit_text("```{fish}\nset fish_trace 1\necho a\necho b\n```\n\n```{fish}\necho c\nset -e fish_trace\necho d\n```")
  shown <- grep("^## ", strsplit(md, "\n")[[1]], value = TRUE)
  expect_equal(shown, c("## > echo a", "## a", "## > echo b", "## b", "## > echo c", "## c", "## > set -e fish_trace", "## d"))
})

test_that("fish_trace hides conch's own commands wherever R stopped reading the last output", {
  own <- c("-> __conch_next\n", "--> set -l fish_trace\n")
  rest <- paste0(
    "-> eval \"builtin source '/tmp/conch1a.fish' </dev/null\"\n--> source /tmp/conch1a.fish\n",
    "----> echo a\na\n"
  )
  for (start in list(own, own[2], character())) {
    expect_equal(untrace_fish(paste(c(start, rest), collapse = ""), "conch1a"), "> echo a\na\n")
  }
})

test_that("fish_add_path works, though what it needs is in a file conch leaves out", {
  local_fresh_sessions("fish")
  dir <- normalizePath(withr::local_tempdir())
  fish_run(paste("fish_add_path", dir))
  expect_equal(fish_get("PATH")[1], dir)
  expect_equal(sum(fish_get("PATH") == dir), 1)
})

test_that("command_starts() splits fish code with fish's own parser", {
  skip_if_no_shell("fish")
  split <- function(...) conch:::command_starts(c(...), "fish")
  expect_equal(
    split(
      "echo a", "", "# a comment", "for i in 1 2", "  echo $i", "end", "if true; echo x", "else", "  echo y", "end",
      "echo one \\", "  two", "set s 'a", "b'", "true |", "  cat", "true", "  and echo z", "echo (pwd", ")"
    ),
    list(starts = c(1L, 2L, 3L, 4L, 7L, 11L, 13L, 15L, 17L, 18L, 19L), complete = TRUE)
  )
  expect_equal(split("function f", "  echo hi", "end; f", "begin", "  true", "end"), list(starts = c(1L, 4L), complete = TRUE))
  expect_equal(split("echo a", "echo 'open"), list(starts = 1L, complete = FALSE))
  # it doesn't run anything
  file <- withr::local_tempfile()
  split(paste0("touch '", file, "'"), paste0("echo (touch '", file, "')"))
  expect_false(file.exists(file))
})

test_that("fish chunks share one shell, with output after each command", {
  local_fresh_sessions("fish")
  md <- knit_text("```{fish}
set x 5
for i in 1 2
  echo \"loop $i\"
end
echo $x
```

```{fish, collapse=TRUE}
echo \"still $x\"
false
echo $status
```

```{r}
fish_get(\"x\")
```")
  expect_match(md, "``` fish\nset x 5\nfor i in 1 2\n  echo \"loop $i\"\nend\n```\n\n```\n## loop 1\n## loop 2\n```", fixed = TRUE)
  expect_match(md, "``` fish\necho $x\n```\n\n```\n## 5\n```", fixed = TRUE)
  expect_match(md, "echo \"still $x\"\n## still 5\nfalse\necho $status\n## 1", fixed = TRUE)
  expect_match(md, "## [1] \"5\"", fixed = TRUE)
})

test_that("$status and $pipestatus carry over from one fish command to the next", {
  local_fresh_sessions("fish")
  md <- knit_text("```{fish}\nfalse\necho \"status $status\"\nfalse | true | false\necho $pipestatus\necho next\n```")
  expect_match(md, "## status 1", fixed = TRUE)
  expect_match(md, "false | true | false\necho $pipestatus\n```\n\n```\n## 1 0 1\n```", fixed = TRUE)
  expect_match(md, "``` fish\necho next\n```", fixed = TRUE)
})

test_that("a failing fish chunk stops the render, unless error = TRUE", {
  local_fresh_sessions("fish")
  expect_error(knit_text("```{fish, error=FALSE}\necho before\nno_such_command_xyz\n```"), "fish exited with status 127")
  md <- knit_text("```{fish, error=TRUE}\necho before\nno_such_command_xyz\nset y 2\n```\n\n```{fish}\necho $y\n```")
  expect_match(md, "## before", fixed = TRUE)
  expect_match(md, "## fish (line 2):", fixed = TRUE)
  expect_match(md, "## 2", fixed = TRUE)
  md <- knit_text("```{fish, error=TRUE}\nexec true\n```\n\n```{fish}\necho \"[$y]\"\n```")
  expect_match(md, "the fish session ended", fixed = TRUE)
  expect_match(md, "## []", fixed = TRUE)
})

test_that("a cached fish chunk still sets up the shell for later chunks", {
  local_fresh_sessions("fish")
  dir <- withr::local_tempdir()
  doc <- "```{fish, a, cache=TRUE}\nset z 7\necho ran >>log\n```\n\n```{fish}\necho \"z=$z\"\n```"
  expect_match(knit_text(doc, dir), "z=7", fixed = TRUE)
  fish_restart(NULL)
  expect_match(knit_text(doc, dir), "z=7", fixed = TRUE)
})

test_that("fish_set() and fish_get() round-trip", {
  local_fresh_sessions("fish")
  vals <- list(
    a = "plain", b = c("two words", "it's \\ $x (pwd) *", "two\nlines", "", "-x", "a\\'b\\\\"),
    c = character(), d = "", e = "é → 日本"
  )
  do.call(fish_set, vals)
  for (nm in names(vals)) expect_identical(fish_get(nm), vals[[nm]], info = nm)
  fish_set(n = 3, big = 1e6, yes = TRUE)
  expect_equal(fish_run("echo $n $big $yes (count $b)", intern = TRUE), "3 1000000 TRUE 6")
  # an exported variable stays one
  fish_run("set -gx SHOWN a")
  fish_set(SHOWN = "b c")
  expect_equal(fish_run("printenv SHOWN", intern = TRUE), "b c")
  expect_error(fish_get("no_such_variable"), "no_such_variable")
  expect_error(fish_set(m = c(k = "v")), "fish has no associative arrays")
  expect_error(fish_set(m = NA), "missing values")
  expect_error(fish_set(status = 1))
})

test_that("colors: true asks programs for color in fish, for that chunk only", {
  local_fresh_sessions("fish")
  local_format("html")
  withr::local_envvar(TERM = "dumb", FORCE_COLOR = NA, CLICOLOR_FORCE = NA, NO_COLOR = "1")
  dir <- withr::local_tempdir()
  writeLines(c("one", "two"), file.path(dir, "x.txt"))
  knit <- function(..., options = ", colors=TRUE") {
    knit_text(paste0("```{fish", options, "}\n", paste(c(...), collapse = "\n"), "\n```"), dir)
  }
  show <- "echo \"[$FORCE_COLOR|$CLICOLOR_FORCE|$NO_COLOR|$TERM]\""
  expect_match(knit(show), "[1|1||xterm-256color]", fixed = TRUE)
  expect_match(knit(show, options = ""), "[||1|dumb]", fixed = TRUE)

  expect_match(knit("grep one x.txt"), "<span[^>]*>one</span>")
  # what another program reads has no codes
  expect_no_match(knit("grep one x.txt | cat; echo (grep one x.txt)"), "<span")
  expect_no_match(knit("grep one x.txt", options = ""), "<span")
  # and fish's own functions are back
  expect_no_match(fish_run("functions ls grep", intern = TRUE), "__conch")

  # the document's own functions and aliases stay, whenever it makes them
  fish_run(c("alias grep 'command grep -n'", "function ls; echo mine; end"))
  for (options in c(", colors=TRUE", "")) {
    md <- knit("grep one x.txt; ls", options = options)
    expect_match(md, "1:one", fixed = TRUE)
    expect_match(md, "mine", fixed = TRUE)
  }
})

test_that("R can say which fish to run", {
  skip_if_no_shell("fish")
  local_fresh_sessions("fish")
  withr::local_options(conch.fish = "/no/such/fish")
  expect_error(fish_run("echo a"), "/no/such/fish|can't find")
  withr::local_options(conch.fish = unname(Sys.which("fish")))
  expect_equal(fish_run("echo a", intern = TRUE), "a")
})

test_that("fish on Windows is an error that says so", {
  local_mocked_bindings(is_windows = function() TRUE)
  expect_error(shell_path("fish"), "can't run fish on Windows yet")
  expect_error(shell_path("fish", "C:/fish.exe"), "can't run fish on Windows yet")
})
