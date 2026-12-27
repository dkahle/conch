test_that("zsh chunks share one shell, and R can read it", {
  local_fresh_sessions()
  out <- knit_text(r"---(
```{zsh}
x=hello
cd /
```

```{zsh}
print -r -- "$x from $PWD"
```

Inline: `r conch::zsh_get("x")`.
)---")
  expect_match(out, "## hello from /", fixed = TRUE)
  expect_match(out, "Inline: hello.", fixed = TRUE)
})

test_that("each command's output follows its code", {
  local_fresh_sessions()
  out <- knit_text(r"---(
```{zsh}
echo one
x=2
echo two $x
for i in 1 2; do
  echo "i=$i"
done
cat <<EOF
body
EOF
```
)---")
  at <- function(s) regexpr(s, out, fixed = TRUE)
  expect_true(all(diff(c(
    at("echo one"), at("## one"), at("x=2"), at("## two 2"),
    at("done"), at("## i=1\n## i=2"), at("EOF\n```"), at("## body")
  )) > 0))
})

test_that("$? and $_ carry over from one command to the next", {
  local_fresh_sessions()
  out <- knit_text(r"---(
```{zsh}
false
echo "status $?"
echo first second
echo "last $_"
```
)---")
  expect_match(out, "## status 1", fixed = TRUE)
  expect_match(out, "## last second", fixed = TRUE)
})

test_that("the status of each part of a pipeline is there for the next command", {
  for (shell in c("zsh", "bash")) {
    local_fresh_sessions(shell)
    name <- if (shell == "zsh") "pipestatus" else "PIPESTATUS"
    out <- knit_text(sprintf("```{%s}\nfalse | true | false\n# all three\necho \"${%s[@]}\"\necho next\n```", shell, name))
    # (so it's in one piece with the pipeline, and what comes after it isn't)
    expect_match(out, sprintf("# all three\necho \"${%s[@]}\"\n```\n\n```\n## 1 0 1\n```", name), fixed = TRUE)
    expect_match(out, sprintf("``` %s\necho next\n```", shell), fixed = TRUE)
  }
})

test_that("collapse = TRUE interleaves output in one block, as for R chunks", {
  local_fresh_sessions()
  out <- knit_text("```{zsh, collapse=TRUE, comment='#'}\necho one\necho two\n```")
  expect_match(out, "``` zsh\necho one\n# one\necho two\n# two\n```", fixed = TRUE)
})

test_that("results = 'hold' and echo = FALSE put the output in one piece", {
  local_fresh_sessions()
  held <- knit_text("```{zsh, results='hold'}\necho one\necho two\n```")
  expect_match(held, "echo one\necho two\n```\n\n```\n## one\n## two", fixed = TRUE)
  hidden <- knit_text("```{zsh, echo=FALSE}\necho one\necho two\n```")
  expect_match(hidden, "## one\n## two", fixed = TRUE)
  some <- knit_text("```{zsh, echo=2}\necho one\necho two\n```")
  expect_no_match(some, "echo one", fixed = TRUE)
  expect_match(some, "echo two", fixed = TRUE)
  # (negative numbers drop lines, as for knitr's own engines)
  most <- knit_text("```{zsh, echo=-1}\necho one\necho two\necho three\n```")
  expect_no_match(most, "echo one", fixed = TRUE)
  expect_match(most, "echo two", fixed = TRUE)
  expect_match(most, "echo three", fixed = TRUE)
})

test_that("messages and traces use the chunk's own line numbers", {
  local_fresh_sessions()
  out <- knit_text(r"---(
```{zsh, error=TRUE}
echo one
no_such_command_xyz
set -x
echo traced
```
)---")
  expect_match(out, "## zsh:2: command not found: no_such_command_xyz", fixed = TRUE)
  expect_match(out, "## +zsh:4> echo traced\n## traced", fixed = TRUE)
  expect_no_match(out, "+zsh:[0-9]+> : ") # the markers' `:` stays hidden
  zsh_run("set +x", intern = TRUE)
})

test_that("a builtin's error names the chunk's own line too", {
  local_fresh_sessions()
  out <- knit_text("```{zsh, error=TRUE}\necho one\necho two\ncd /no_such_dir_xyz\n```")
  expect_match(out, "## zsh:cd:3: no such file or directory: /no_such_dir_xyz", fixed = TRUE)
})

test_that("a syntax error shows up after the command that has it", {
  local_fresh_sessions()
  out <- knit_text("```{zsh, error=TRUE}\necho before\necho \"unterminated\n```")
  at <- function(s) regexpr(s, out, fixed = TRUE)
  expect_true(at("## before") < at("echo \"unterminated"))
  expect_true(at("echo \"unterminated") < at("## zsh:2: unmatched"))
  expect_true(at("## zsh:2: unmatched") > 0)
})

test_that("under set -e, a harmless failure at the end of a chunk keeps the session", {
  local_fresh_sessions()
  out <- knit_text(r"---(
```{zsh, error=TRUE}
set -e
kept=yes
[[ -n "" ]] && echo never
```

```{zsh}
echo "kept: $kept"
set +e
```
)---")
  expect_match(out, "## kept: yes", fixed = TRUE)
})

test_that("a failing chunk stops the render unless error = TRUE", {
  local_fresh_sessions()
  # (plain knitr defaults to error = TRUE; Quarto and rmarkdown use FALSE)
  expect_error(knit_text("```{zsh, error=FALSE}\nprint oops; false\n```"), "status 1:\noops")
  out <- knit_text(r"---(
```{zsh, error=TRUE}
print oops; false
```

```{zsh}
print next
```
)---")
  expect_match(out, "## oops", fixed = TRUE)
  expect_match(out, "## next", fixed = TRUE)
})

test_that("with error = TRUE, a lost session is noted and the next chunk starts fresh", {
  local_fresh_sessions()
  out <- knit_text(r"---(
```{zsh}
y=1
```

```{zsh, error=TRUE}
exit 4
```

```{zsh}
print ${y:-unset}
```
)---")
  expect_match(out, "## Error: the zsh session ended with exit status 4", fixed = TRUE)
  expect_match(out, "## unset", fixed = TRUE)
})

test_that("eval = FALSE skips the code; echo = FALSE hides it", {
  local_fresh_sessions()
  out <- knit_text(r"---(
```{zsh, eval=FALSE}
z=1
```

```{zsh, echo=FALSE}
print ${z:-unset}
```
)---")
  expect_match(out, "## unset", fixed = TRUE)
  expect_no_match(out, "print ${z:-unset}", fixed = TRUE)
})

test_that("the session and timeout chunk options work", {
  local_fresh_sessions()
  out <- knit_text(r"---(
```{zsh, session='a'}
w=1
```

```{zsh, session='b'}
print ${w:-unset}
```

```{zsh, timeout=1, error=TRUE}
sleep 20
```
)---")
  expect_match(out, "## unset", fixed = TRUE)
  expect_match(out, "within 1 seconds", fixed = TRUE)
})

test_that("results = 'asis' passes the output through as markdown", {
  local_fresh_sessions()
  out <- knit_text("```{zsh, results='asis', echo=FALSE}\nprint '**bold**'\n```")
  expect_match(out, "(^|\n)\\*\\*bold\\*\\*")
})

test_that("a cached chunk still sets up the shell for later chunks", {
  local_fresh_sessions()
  dir <- withr::local_tempdir()
  doc <- r"---(
```{zsh, cache=TRUE}
cached=yes
print "pid $$"
```

```{zsh}
print ${cached:-unset}
```
)---"
  first <- knit_text(doc, dir)
  zsh_restart(NULL) # as if this were a new render
  second <- knit_text(doc, dir)
  # the first chunk's output is the saved one (the old shell's pid) ...
  pid_line <- regmatches(first, regexpr("## pid [0-9]+", first))
  expect_match(second, pid_line, fixed = TRUE)
  # ... yet the new shell still got its variable
  expect_match(second, "## yes", fixed = TRUE)
})

test_that("the .Rnw demo knits, with state carried across chunks", {
  local_fresh_sessions()
  skip_if_no_shell("bash")
  # (knitr would color the shell code with the highlight program, and
  # without it prints an error for each piece of code)
  highlight <- knitr::opts_chunk$get("highlight")
  knitr::opts_chunk$set(highlight = FALSE)
  withr::defer(knitr::opts_chunk$set(highlight = highlight))
  dir <- withr::local_tempdir()
  file.copy(system.file("examples", "demo.Rnw", package = "conch"), dir)
  withr::local_dir(dir)
  knitr::knit("demo.Rnw", quiet = TRUE, envir = new.env())
  tex <- paste(readLines("demo.tex"), collapse = "\n")
  expect_match(tex, "## HELLO FROM CONCH!", fixed = TRUE)
  expect_match(tex, "this shell is in\n\\texttt{/tmp}.", fixed = TRUE)
  expect_match(tex, "## 3: apple fig", fixed = TRUE)
  expect_match(tex, "## tick 2", fixed = TRUE)
  expect_match(tex, "the count is 2.", fixed = TRUE)
})

test_that("a blank line before a command shows only when collapse is on, as for R chunks", {
  local_fresh_sessions()
  doc <- "```{zsh}\necho one\n\necho two\n```"
  apart <- knit_text(doc)
  expect_match(apart, "```\n\n``` zsh\necho two\n```", fixed = TRUE)
  together <- knit_text(sub("{zsh}", "{zsh, collapse=TRUE}", doc, fixed = TRUE))
  expect_match(together, "## one\n\necho two\n## two", fixed = TRUE)
})

test_that("a figure's file can be read by everyone who can read the document's", {
  skip_on_os("windows")
  withr::local_dir(withr::local_tempdir())
  mask <- Sys.umask("022")
  withr::defer(Sys.umask(mask))
  writeLines("<svg/>", "private.svg")
  Sys.chmod("private.svg", "600")
  options <- list(fig.path = "figure/", label = "a", dpi = 72)
  expect_equal(unclass(place_figure("private.svg", options, 1))[1], "figure/a-1.svg")
  expect_equal(format(file.mode("figure/a-1.svg")), "644")
})
