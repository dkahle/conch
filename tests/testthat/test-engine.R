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
