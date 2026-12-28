bash_major <- function() as.integer(bash_run("echo ${BASH_VERSINFO[0]}", intern = TRUE))

test_that("bash state carries over between calls, aliases included", {
  local_fresh_sessions("bash")
  bash_run(c(
    "x=5",
    "f() { echo \"f:$1\"; }",
    "alias hi='echo alias-ok'",
    "shopt -s extglob",
    "a=(p q)",
    "cd /"
  ))
  expect_equal(
    bash_run(c(
      "echo $x", "f arg", "hi", "shopt -q extglob && echo opt-ok",
      "echo ${a[1]}", "pwd"
    ), intern = TRUE),
    c("5", "f:arg", "alias-ok", "opt-ok", "q", "/")
  )
})

test_that("bash output comes back exactly, with the exit status", {
  local_fresh_sessions("bash")
  expect_equal(conch:::run_code("printf abc", "bash")$output, "abc")
  expect_equal(bash_run("printf '%s\\n' a '' b ''", intern = TRUE), c("a", "", "b", ""))
  out <- bash_run("echo partial; false", intern = TRUE)
  expect_equal(as.vector(out), "partial")
  expect_equal(attr(out, "status"), 1L)
  expect_equal(bash_run(c("cat", "echo after"), intern = TRUE), "after")
})

test_that("zsh and bash sessions are separate, even with the same name", {
  local_fresh_sessions("bash")
  skip_if_no_zsh()
  bash_run("v=bash")
  zsh_run("v=zsh")
  expect_equal(bash_run("echo $v", intern = TRUE), "bash")
  expect_equal(zsh_run("print $v", intern = TRUE), "zsh")
  bash_restart()
  expect_equal(zsh_run("print $v", intern = TRUE), "zsh")
})

test_that("bash messages name bash and the code's own line numbers", {
  local_fresh_sessions("bash")
  out <- bash_run(c("echo one", "no_such_command_xyz"), intern = TRUE)
  expect_equal(as.vector(out), c("one", "bash: line 2: no_such_command_xyz: command not found"))
  expect_equal(attr(out, "status"), 127L)
  # a function defined in an earlier call reports its own lines
  bash_run(c("", "g() {", "  nope_inside_xyz", "}"))
  expect_equal(as.vector(bash_run("g", intern = TRUE)), "bash: line 3: nope_inside_xyz: command not found")
})

test_that("a bash syntax error doesn't end the session", {
  local_fresh_sessions("bash")
  bash_run("keep=1")
  out <- bash_run('echo "unterminated', intern = TRUE)
  expect_match(out, "unexpected EOF", all = FALSE)
  expect_gt(attr(out, "status"), 0)
  expect_equal(bash_run("echo $keep", intern = TRUE), "1")
})

test_that("`exit` ends a bash session with a clear error", {
  local_fresh_sessions("bash")
  bash_run("gone=1")
  expect_error(bash_run("exit 3"), "the bash session ended with exit status 3")
  expect_equal(bash_run("echo ${gone:-unset}", intern = TRUE), "unset")
})

test_that("a timeout kills the bash session", {
  local_fresh_sessions("bash")
  bash_run("marker=1")
  expect_error(bash_run("sleep 30", timeout = 1), "bash didn't finish within 1 seconds")
  expect_equal(bash_run("echo ${marker:-fresh}", intern = TRUE), "fresh")
})

test_that("a timeout also kills what the bash session started", {
  local_fresh_sessions("bash")
  bash_run("sleep 60 & bgpid=$!", intern = TRUE)
  bg <- bash_get("bgpid")
  # (asked of another bash, as on Windows only bash knows its process ids)
  running <- function() {
    is.null(attr(bash_run(paste("kill -0", bg), session = "other", intern = TRUE), "status"))
  }
  expect_true(running())
  expect_error(bash_run("sleep 30", timeout = 1), "within 1 seconds")
  # (allow a moment for it to be reaped)
  for (i in 1:20) if (!running()) break else Sys.sleep(0.1)
  expect_false(running())
})

test_that("bash `set -x` traces look as they do under `bash -c`", {
  local_fresh_sessions("bash")
  bash_run("set -x")
  expect_equal(bash_run("echo hi", intern = TRUE), c("+ echo hi", "hi"))
  expect_equal(bash_run("printf no-newline", intern = TRUE), c("+ printf no-newline", "no-newline"))
  expect_equal(
    bash_run(c("y=$(echo sub)", "set +x", "echo untraced"), intern = TRUE),
    c("++ echo sub", "+ y=sub", "+ set +x", "untraced")
  )
})

test_that("bash `set -v` doesn't echo conch's command line", {
  local_fresh_sessions("bash")
  bash_run("set -v")
  expect_equal(bash_run("echo hi", intern = TRUE), c("echo hi", "hi"))
})

test_that("bash code that redirects stdout can't hang the session", {
  local_fresh_sessions("bash")
  expect_equal(bash_run(c("exec 5>&1 >/dev/null", "echo hidden"), intern = TRUE), character())
  expect_equal(bash_run(c("exec >&5", "echo back"), intern = TRUE), "back")
})

test_that("UTF-8 survives the round trip through bash", {
  local_fresh_sessions("bash")
  expect_equal(bash_run("echo 'héllo ✓'", intern = TRUE), "héllo ✓")
  bash_set(x = "naïve ✓")
  expect_equal(bash_get("x"), "naïve ✓")
  out <- knit_text("```{bash}\necho \"$x\" 'α ≤ β'\n```")
  expect_match(out, "## naïve ✓ α ≤ β", fixed = TRUE)
})

test_that("emoji don't shift what comes after them", {
  # (R on Windows can count one as two characters)
  shells <- "\U1F41A\U1F41A\U1F41A"
  for (shell in c("bash", if (nzchar(Sys.which("zsh"))) "zsh")) {
    local_fresh_sessions(shell)
    res <- run_code(c(paste("echo", shells), "echo next", "(exit 3)"), shell, starts = 1:3)
    expect_equal(res$units, c(paste0(shells, "\n"), "next\n", ""))
    expect_equal(res$status, 3)
  }
})

test_that("command_starts() splits bash code with bash's own parser", {
  skip_if_no_shell("bash")
  code <- c(
    "A=1   # a comment with an unmatched \"quote", #  1 new
    "cat <<EOF",                                    #  2 new
    "heredoc body; if",                             #  3
    "EOF",                                          #  4
    "echo a \\",                                    #  5 new
    "  b",                                          #  6
    "if true; then",                                #  7 new
    "  echo y",                                     #  8
    "fi",                                           #  9
    "true &&",                                      # 10 new
    "  echo z",                                     # 11
    "{ echo not closed by this }",                  # 12 new
    "}",                                            # 13
    "case x in",                                    # 14 new
    "  x) echo;;",                                  # 15
    "esac",                                         # 16
    "echo !(x) $(( 1 << 2 ))"                       # 17 new
  )
  expect_equal(
    conch:::command_starts(code, "bash"),
    list(starts = c(1L, 2L, 5L, 7L, 10L, 12L, 14L, 17L), complete = TRUE)
  )
  expect_false(conch:::command_starts(c("echo ok", "cat <<EOF", "no end"), "bash")$complete)
  expect_false(conch:::command_starts(c("echo ok", "echo \\"), "bash")$complete)
  canary <- withr::local_tempfile()
  conch:::command_starts(c("echo hi", paste("touch", shQuote(canary))), "bash")
  expect_false(file.exists(canary))
})

test_that("bash chunks share one shell, with output after each command", {
  local_fresh_sessions("bash")
  out <- knit_text(r"---(
```{bash}
x=hello
cd /
```

```{bash}
echo "$x from $PWD"
false
echo "status $?"
echo first second
echo "last $_"
for i in 1 2; do
  echo "i=$i"
done
```

Inline: `r conch::bash_get("x")`.
)---")
  at <- function(s) regexpr(s, out, fixed = TRUE)
  expect_true(all(diff(c(
    at("## hello from /"), at("## status 1"), at("## last second"),
    at("done"), at("## i=1\n## i=2")
  )) > 0))
  expect_true(at('echo "status $?"') < at("## status 1"))
  expect_match(out, "Inline: hello.", fixed = TRUE)
})

test_that("bash chunk errors: line numbers, syntax errors, set -e and exit", {
  local_fresh_sessions("bash")
  out <- knit_text(r"---(
```{bash, error=TRUE}
echo one
no_such_command_xyz
```

```{bash, error=TRUE}
echo before
echo "unterminated
```

```{bash, error=TRUE}
set -e
kept=yes
[[ -n "" ]] && echo never
```

```{bash, error=TRUE}
echo "kept: $kept"
exit 4
```

```{bash}
echo ${kept:-unset}
```
)---")
  at <- function(s) regexpr(s, out, fixed = TRUE)
  expect_match(out, "## bash: line 2: no_such_command_xyz: command not found", fixed = TRUE)
  expect_true(at("## before") < at('echo "unterminated'))
  expect_true(at('echo "unterminated') < at("## bash: line 2: unexpected EOF"))
  expect_match(out, "## kept: yes", fixed = TRUE)
  expect_match(out, "## Error: the bash session ended with exit status 4", fixed = TRUE)
  expect_match(out, "## unset", fixed = TRUE)
  expect_error(knit_text("```{bash, error=FALSE}\necho oops; false\n```"), "bash exited with status 1:\noops")
})

test_that("a cached bash chunk still sets up the shell for later chunks", {
  local_fresh_sessions("bash")
  dir <- withr::local_tempdir()
  doc <- r"---(
```{bash, cache=TRUE}
cached=yes
echo "pid $$"
```

```{bash}
echo ${cached:-unset}
```
)---"
  first <- knit_text(doc, dir)
  bash_restart(NULL)
  second <- knit_text(doc, dir)
  pid_line <- regmatches(first, regexpr("## pid [0-9]+", first))
  expect_match(second, pid_line, fixed = TRUE)
  expect_match(second, "## yes", fixed = TRUE)
})

test_that("bash_get() converts each kind of variable", {
  local_fresh_sessions("bash")
  bash_run(c(
    "s='two words'",
    "declare -i n=42",
    "a=(x '' 'y z')",
    "e=()",
    "declare -ai ia=(1 2)",
    "nl=$'line1\\nline2'",
    "export ex=1",
    "MYFILE=ok"
  ))
  expect_equal(bash_get("s"), "two words")
  expect_identical(bash_get("n"), 42L)
  expect_equal(bash_get("a"), c("x", "", "y z"))
  expect_equal(bash_get("e"), character())
  expect_identical(bash_get("ia"), 1:2)
  expect_equal(bash_get("nl"), "line1\nline2")
  expect_equal(bash_get("ex"), "1")
  expect_equal(bash_get("MYFILE"), "ok")
  expect_type(bash_get("PATH"), "character")
  expect_error(bash_get("never_set"), "bash variable `never_set` is not set")
  expect_error(bash_get("1bad"), "valid bash variable name")
})

test_that("bash_set() and bash_get() round-trip, whatever options are set", {
  local_fresh_sessions("bash")
  bash_run("set -u -x")
  bash_set(
    s = "it's \"quoted\" $HOME `cmd`",
    v = c("a b", "", "c"),
    big = 1e6,
    flag = TRUE,
    none = character()
  )
  expect_equal(bash_get("s"), "it's \"quoted\" $HOME `cmd`")
  expect_equal(bash_get("v"), c("a b", "", "c"))
  expect_equal(bash_get("big"), "1000000")
  expect_equal(bash_get("flag"), "TRUE")
  expect_equal(bash_get("none"), character())
  expect_error(bash_get("nope"), "not set")
  expect_equal(bash_run("echo ${__conch_t-gone}", intern = TRUE)[2], "gone")
})

test_that("bash_set() can change a variable's type, and keeps exports", {
  local_fresh_sessions("bash")
  bash_run(c("x=(1 2)", "export E=old", "declare -ix n=1"))
  bash_set(x = "scalar", E = "new", n = "text")
  expect_equal(bash_get("x"), "scalar")
  expect_equal(bash_run("printenv E", intern = TRUE), "new")
  expect_equal(bash_get("n"), "text")
  expect_equal(bash_run("printenv n", intern = TRUE), "text")
  bash_set(x = c("back", "to array"))
  expect_equal(bash_get("x"), c("back", "to array"))
})

test_that("associative arrays round-trip in bash 4 and later", {
  local_fresh_sessions("bash")
  if (bash_major() < 4) {
    expect_error(bash_set(h = c(k = "v")), "has no associative arrays")
    skip("this bash has no associative arrays")
  }
  bash_run("declare -A h0=([b]=2 [a]=1)")
  expect_equal(bash_get("h0"), c(a = "1", b = "2"))
  bash_set(h = c(k1 = "v1", `a key` = "v 2"))
  expect_equal(bash_get("h"), c(`a key` = "v 2", k1 = "v1"))
  bash_set(h = "now a scalar")
  expect_equal(bash_get("h"), "now a scalar")
})
