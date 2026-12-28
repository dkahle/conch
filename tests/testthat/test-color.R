# Knit R Markdown text as for a format of pandoc's ("html", "latex", ...), or
# for none in particular, as knit() alone does (NULL).
knit_for <- function(to, text) {
  old <- knitr::opts_knit$get("rmarkdown.pandoc.to")
  on.exit(knitr::opts_knit$set(rmarkdown.pandoc.to = old))
  knitr::opts_knit$set(rmarkdown.pandoc.to = to)
  knit_text(text)
}

chunk <- function(..., opts = "", shell = "bash") {
  paste0("```{", shell, opts, "}\n", paste(c(...), collapse = "\n"), "\n```\n")
}

# The text of a finished HTML block, as a browser shows it.
shown <- function(html) {
  x <- gsub("<[^>]*>", "", html)
  x <- gsub("&lt;", "<", gsub("&gt;", ">", x, fixed = TRUE), fixed = TRUE)
  gsub("&amp;", "&", gsub("&#126;", "~", x, fixed = TRUE), fixed = TRUE)
}

red <- "printf '\\033[31mred\\033[0m\\n'"

# Marks as show_codes() writes them, for HTML.
marked <- function(x, to = "html", options = list(results = "markup")) {
  old <- knitr::opts_knit$get(c("rmarkdown.pandoc.to", "out.format"))
  on.exit(knitr::opts_knit$set(rmarkdown.pandoc.to = old[[1]], out.format = old[[2]]))
  knitr::opts_knit$set(rmarkdown.pandoc.to = to, out.format = "markdown")
  show_codes(x, options)
}

test_that("strip_codes() takes out every kind of escape code, and only those", {
  codes <- c(
    "\033[31m", "\033[m", "\033[1;38;5;208m", "\033[38:2::255:0:0m", "\033[2K", "\033[?25l",
    "\033[10;20H", "\033]0;a title\007", "\033]8;;https://example.com\033\\", "\033(B",
    "\033=", "\0337", "\033[>4;2m", "\033[0 q", "\033P1$r0m\033\\"
  )
  expect_equal(strip_codes(paste0("a", codes, "b")), rep("ab", length(codes)))
  # (cut short, at the end of the output)
  expect_equal(strip_codes(c("a\033", "a\033[", "a\033[3", "a\033]0;t")), rep("a", 4))
  plain <- c("", "a [31m b", "caf\u00e9 \u2713", "tab\there", "{} \\033[31m")
  expect_identical(strip_codes(plain), plain)
})

test_that("show_codes() leaves output without codes alone", {
  x <- c("one\n", "", "two <b>&\n\nthree")
  expect_identical(marked(x), x)
  expect_identical(marked(x, NULL), x)
})

test_that("a style goes on until it's turned off, over lines and commands", {
  out <- marked(c("a\033[1mb\nc\n", "d\033[22me\n"))
  expect_equal(out, c("a\033{bold}b\033{}\n\033{bold}c\033{}\n", "\033{bold}d\033{}e\n"))
  out <- marked("\033[1;3;4mx\033[23my\033[24mz\033[mw")
  expect_equal(out, "\033{bold,italic,underline}x\033{}\033{bold,underline}y\033{}\033{bold}z\033{}w")
  # codes with nothing between them leave no marks
  expect_equal(marked("\033[31m\033[0mplain\033[0m\n"), "plain\n")
})

test_that("next_style() knows the ways to write a color", {
  expect_equal(next_style(list(), "31"), list(fg = "1"))
  expect_equal(next_style(list(), "91;44"), list(fg = "9", bg = "4"))
  expect_equal(next_style(list(), "104"), list(bg = "12"))
  expect_equal(next_style(list(), "38;5;9"), list(fg = "9"))
  expect_equal(next_style(list(), "38;5;208"), list(fg = "#ff8700"))
  expect_equal(next_style(list(), "48;5;244"), list(bg = "#808080"))
  expect_equal(next_style(list(), "1;38;2;1;2;255;4"), list(bold = TRUE, fg = "#0102ff", underline = TRUE))
  expect_equal(next_style(list(), "38:2::1:2:255"), list(fg = "#0102ff"))
  expect_equal(next_style(list(), "38:2:1:2:255"), list(fg = "#0102ff"))
  expect_equal(next_style(list(), "4:3"), list(underline = TRUE))
  # the color of the underline isn't shown, and its numbers aren't codes
  expect_equal(next_style(list(), "58;5;1"), list())
  on <- list(bold = TRUE, fg = "1", bg = "2")
  expect_equal(next_style(on, "39"), list(bold = TRUE, bg = "2"))
  expect_equal(next_style(on, "49"), list(bold = TRUE, fg = "1"))
  expect_equal(next_style(on, ""), list())
  expect_equal(next_style(on, "0;4"), list(underline = TRUE))
  # what makes no sense changes nothing
  for (bad in c("38;5;999", "38;5", "38;2;1;2", "38", "77")) expect_equal(next_style(on, bad), on)
})

test_that("colors of text are as readable on white as on black", {
  ratio <- function(a, b) (max(a, b) + 0.05) / (min(a, b) + 0.05)
  # (all but black and white, which become the page's own text color)
  for (color in c(own_sixteen[-c(1, 8, 16)], "#0000ff", "#00ff00", "#ffff00", "#ff8700")) {
    y <- lightness(readable(color))
    expect_gt(ratio(y, 0), 4.5)
    expect_gt(ratio(y, 1), 4.5)
  }
  expect_equal(style_mark(list(fg = "0")), "")
  expect_equal(style_mark(list(fg = "15")), "")
  # with a background, the colors are the program's own, or else ones that show
  expect_equal(style_mark(list(fg = "0", bg = "7")), "\033{on=#000000#e5e5e5}")
  expect_equal(style_mark(list(bg = "3")), "\033{on=#000000#e5e510}")
  expect_equal(style_mark(list(bg = "4")), "\033{on=#ffffff#2472c8}")
  expect_equal(style_mark(list(inverse = TRUE)), "\033{on=#ffffff#555555}")
  expect_equal(style_mark(list(inverse = TRUE, fg = "0", bg = "7")), "\033{on=#e5e5e5#000000}")
})

test_that("codes in a chunk's output become colors in HTML", {
  for (shell in c("bash", "zsh")) {
    if (!nzchar(Sys.which(shell))) next
    local_fresh_sessions(shell)
    out <- knit_for("html", chunk(red, "echo plain", shell = shell))
    expect_no_match(out, "\033", fixed = TRUE)
    expect_match(out, '~~~\\{=html\\}\n<pre><code>## <span style="color:#[0-9a-f]{6};[^"]*">red</span></code></pre>\n~~~')
    # output without codes stays in the block knitr makes
    expect_match(out, "```\n## plain\n```", fixed = TRUE)
  }
})

test_that("the text of colored output is what the program printed", {
  local_fresh_sessions("bash")
  # (R on Windows can count an emoji as two characters)
  text <- "\U1F41A\U1F41A <b>&amp; \"q\" 'r' ~~~ ``` a  b $x \\y \u00e9\u2713"
  bash_set(text = text)
  out <- knit_for("html", chunk(
    "printf '\\033[32m%s\\033[0m|%s\\n' \"$text\" \"$text\"", opts = ", echo=FALSE, comment=''"
  ))
  block <- sub("(?s).*<code>(.*)</code>.*", "\\1", out, perl = TRUE)
  expect_equal(shown(block), paste0(text, "|", text))
  expect_equal(lengths(regmatches(out, gregexpr("~~~", out, fixed = TRUE))), 2)
})

test_that("other formats get clean text, the same as without codes", {
  local_fresh_sessions("bash")
  code <- function(on, off) sprintf("printf '%sred%s one\\n'", on, off)
  output <- function(out) sub("(?s).*?\n```\n\n", "", out, perl = TRUE)
  for (to in list(NULL, "gfm", "docx", "typst", "markdown+smart")) {
    colored <- knit_for(to, chunk(code("\\033[1;31m", "\\033[0m")))
    expect_no_match(output(colored), "\033", fixed = TRUE)
    expect_equal(output(colored), output(knit_for(to, chunk(code("", "")))))
    expect_match(colored, "```\n## red one\n```", fixed = TRUE)
  }
})

test_that("output without codes is the same whether or not it could have colors", {
  local_fresh_sessions("bash")
  code <- c("echo '<b>& ~~~ $x'", "printf 'a\\n\\nb'", "no_such_command_xyz", "for i in 1 2; do echo $i; done")
  for (opts in c("", ", collapse=TRUE", ", results='hold'", ", results='asis'", ", echo=FALSE, comment=NA")) {
    text <- chunk(code, opts = paste0(", error=TRUE", opts))
    expect_identical(knit_for("html", text), knit_for(NULL, text))
  }
})

test_that("colors go with the chunk options for output", {
  local_fresh_sessions("bash")
  span <- '<span style="[^"]*">red</span>'
  hold <- knit_for("html", chunk(red, "echo two", opts = ", results='hold'"))
  expect_match(hold, paste0("<pre><code>## ", span, "\n## two</code></pre>"))
  # (the document gets it as it is, so there's nowhere for a style to go)
  asis <- knit_for("html", chunk(red, opts = ", results='asis'"))
  expect_match(asis, "\n\nred\n", fixed = TRUE)
  expect_no_match(asis, "span", fixed = TRUE)
  hide <- knit_for("html", chunk(red, opts = ", results='hide'"))
  expect_no_match(hide, "span", fixed = TRUE)
  comment <- knit_for("html", chunk(red, opts = ", comment='#>'"))
  expect_match(comment, paste0("<code>#&gt; ", span))
  class <- knit_for("html", chunk(red, opts = ", class.output='big', attr.output='data-x=\"1\"'"))
  expect_match(class, '<pre class="big" data-x="1"><code>## <span', fixed = TRUE)
  # with collapse, the colored output stands alone, and the rest is as before
  collapse <- knit_for("html", chunk("echo one", red, "echo two", opts = ", collapse=TRUE"))
  expect_match(collapse, "echo one\n## one\nprintf", fixed = TRUE)
  expect_match(collapse, paste0("~~~\\{=html\\}\n<pre><code>## ", span, "</code></pre>\n~~~\n"))
  expect_match(collapse, "echo two\n## two\n```", fixed = TRUE)
})

test_that("colored output stays in the list or quote its chunk is in", {
  local_fresh_sessions("bash")
  text <- gsub("(?m)^(?=.)", "  ", chunk(red), perl = TRUE)
  out <- knit_for("html", paste0("- item\n\n", text))
  expect_match(out, "\n  ~~~\\{=html\\}\n  <pre><code>## <span [^\n]*</code></pre>\n  ~~~\n")
})

test_that("messages about a failure have no codes", {
  local_fresh_sessions("bash")
  e <- expect_error(
    knit_for("html", chunk(red, "false", opts = ", error=FALSE")),
    "bash exited with status 1"
  )
  expect_match(conditionMessage(e), "red", fixed = TRUE)
  expect_no_match(conditionMessage(e), "\033", fixed = TRUE)
  # nor do they take the color the program left on
  out <- knit_for("html", chunk("printf '\\033[31mred\\n'; exit 3", opts = ", error=TRUE"))
  expect_match(out, "</span>\n## Error: the bash session ended with exit status 3", fixed = TRUE)
})

test_that("a cached chunk keeps its colors", {
  local_fresh_sessions("bash")
  old <- knitr::opts_knit$get("rmarkdown.pandoc.to")
  withr::defer(knitr::opts_knit$set(rmarkdown.pandoc.to = old))
  knitr::opts_knit$set(rmarkdown.pandoc.to = "html")
  dir <- withr::local_tempdir()
  text <- chunk(red, "n=$((n + 1))", opts = " c, cache=TRUE")
  first <- knit_text(text, dir)
  expect_match(first, "<span", fixed = TRUE)
  expect_equal(knit_text(text, dir), first)
  expect_equal(bash_get("n"), "2")
})

test_that("codes become colors in LaTeX", {
  local_fresh_sessions("bash")
  out <- knit_for("latex", chunk(
    "printf '\\033[1;31mred\\033[0m  {a} \\\\b 5%% $x\\n\\n\\033[44mblue\\033[0m\\n'", "echo plain"
  ))
  expect_match(out, "~~~{=latex}\n\\begin{flushleft}", fixed = TRUE)
  expect_match(out, "\\textcolor[rgb]{0.812,0.275,0.275}{\\textbf{red}}\\ \\ \\{a\\}\\ \\textbackslash{}b\\ 5\\%\\ \\$x\\\\\n", fixed = TRUE)
  expect_match(out, "\\colorbox[rgb]{0.141,0.447,0.784}", fixed = TRUE)
  expect_match(out, "```\n## plain\n```", fixed = TRUE)
})

test_that("codes become colors in a .Rnw document", {
  local_fresh_sessions("bash")
  # (knit() leaves the format it found and its hooks in place)
  old <- knitr::opts_knit$get("out.format")
  hooks <- knitr::knit_hooks$get()
  withr::defer({
    knitr::opts_knit$set(out.format = old)
    knitr::knit_hooks$restore(hooks)
  })
  out <- knit_text(paste(
    "\\documentclass{article}", "\\begin{document}", "<<a, engine='bash'>>=", red, "echo plain", "@",
    "\\end{document}", sep = "\n"
  ))
  expect_match(out, "\\begin{flushleft}\\ttfamily", fixed = TRUE)
  expect_match(out, "\\textcolor[rgb]{0.812,0.275,0.275}{red}", fixed = TRUE)
  expect_match(out, "\\begin{verbatim}\n## plain\n\\end{verbatim}", fixed = TRUE)
  expect_no_match(out, "~~~", fixed = TRUE)
  expect_no_match(out, "\033", fixed = TRUE)
})

test_that("colors: true asks programs for color, for that chunk only", {
  look <- c(
    'echo "${FORCE_COLOR-unset} ${CLICOLOR_FORCE-unset} ${NO_COLOR-unset} ${TERM-unset}"'
  )
  for (shell in c("bash", "zsh")) {
    if (!nzchar(Sys.which(shell))) next
    withr::local_envvar(FORCE_COLOR = NA, CLICOLOR_FORCE = NA, NO_COLOR = "1", TERM = "dumb")
    local_fresh_sessions(shell)
    ask <- knit_for("html", chunk(look, opts = ", colors=TRUE", shell = shell))
    expect_match(ask, "## 1 1 unset xterm-256color", fixed = TRUE)
    after <- knit_for("html", chunk(look, "typeset -f ls git grep diff", opts = ", error=TRUE", shell = shell))
    expect_match(after, "## unset unset 1 dumb", fixed = TRUE)
    expect_no_match(after, "conch", fixed = TRUE)
    # it's off unless asked for, and pointless where no color shows
    for (to in list(NULL, "gfm")) {
      out <- knit_for(to, chunk(look, opts = ", colors=TRUE", shell = shell))
      expect_match(out, "## unset unset 1 dumb", fixed = TRUE)
    }
  }
})

test_that("options(conch.colors = TRUE) does it for every chunk that doesn't say", {
  withr::local_options(conch.colors = TRUE)
  withr::local_envvar(FORCE_COLOR = NA)
  local_fresh_sessions("bash")
  look <- 'echo "color ${FORCE_COLOR-unset}"'
  expect_match(knit_for("html", chunk(look)), "## color 1", fixed = TRUE)
  expect_match(knit_for("html", chunk(look, opts = ", colors=FALSE")), "## color unset", fixed = TRUE)
  # (it's for chunks: bash_run() runs code as it is)
  expect_equal(as.vector(bash_run(look, intern = TRUE)), "color unset")
})

test_that("`colors` has to be TRUE or FALSE", {
  local_fresh_sessions("bash")
  expect_error(knit_for("html", chunk("echo", opts = ", colors='red'")), "`colors` must be TRUE or FALSE")
})

test_that("ls, grep, diff and git give color, but not to a pipe", {
  skip_if(!nzchar(Sys.which("grep")), "grep is not installed")
  for (shell in c("bash", "zsh")) {
    if (!nzchar(Sys.which(shell))) next
    withr::local_envvar(TERM = "dumb", GREP_COLORS = NA, GREP_COLOR = NA)
    local_fresh_sessions(shell)
    dir <- withr::local_tempdir()
    dir.create(file.path(dir, "folder"))
    run <- function(...) {
      set <- switch(shell, bash = bash_set, zsh = zsh_set)
      set(dir = normalizePath(dir, "/"))
      knit_for("html", chunk('cd "$dir"', ..., opts = ", colors=TRUE, comment=''", shell = shell))
    }
    expect_match(run("ls"), "<span [^>]*>folder</span>")
    expect_match(run("echo needle in hay | grep needle"), "<span [^>]*>needle</span> in hay")
    piped <- run("ls | cat", "x=$(echo needle | grep needle)", 'printf "%q\\n" "$x"')
    expect_no_match(piped, "span", fixed = TRUE)
    expect_match(piped, "```\nfolder\n```", fixed = TRUE)
    expect_match(piped, "```\nneedle\n```", fixed = TRUE)
    # exit statuses come through, and so do a trace's lines
    status <- run("echo a | grep b", 'echo "status $?"', "set -x", "grep b </dev/null", "set +x")
    expect_match(status, "status 1", fixed = TRUE)
    expect_match(status, if (shell == "bash") "\n+ grep b\n" else "> grep b\n", fixed = TRUE)
    expect_no_match(status, "conch", fixed = TRUE)
  }
})

test_that("an alias with --color=auto gives color too", {
  skip_if(!nzchar(Sys.which("grep")), "grep is not installed")
  for (shell in c("bash", "zsh")) {
    if (!nzchar(Sys.which(shell))) next
    withr::local_envvar(TERM = "dumb", GREP_COLORS = NA, GREP_COLOR = NA)
    local_fresh_sessions(shell)
    knit_for("html", chunk("alias grep='grep --color=auto'", shell = shell))
    out <- knit_for("html", chunk(
      "echo 'a needle' | grep 'a needle'", "echo x--color | grep -- --color",
      opts = ", colors=TRUE, comment=''", shell = shell
    ))
    expect_match(out, "<span [^>]*>a needle</span>")
    # (what comes after -- isn't an option)
    expect_match(out, "x<span [^>]*>--color</span>")
  }
})

test_that("a function of the user's own stays theirs", {
  local_fresh_sessions("bash")
  out <- knit_for("html", chunk("ls() { echo mine; }"))
  out <- knit_for("html", chunk("ls", opts = ", colors=TRUE"))
  expect_match(out, "## mine", fixed = TRUE)
  expect_match(knit_for("html", chunk("ls")), "## mine", fixed = TRUE)
})

test_that("what a chunk with colors sets is there for the next one", {
  local_fresh_sessions("bash")
  knit_for("html", chunk("export TERM=vt100 NO_COLOR=2", "x=5", opts = ", colors=TRUE"))
  expect_equal(as.vector(bash_run('echo "$TERM $NO_COLOR $x"', intern = TRUE)), "vt100 2 5")
})

test_that("bash_run() gives a program's output as it is", {
  local_fresh_sessions("bash")
  expect_equal(as.vector(bash_run(red, intern = TRUE)), "\033[31mred\033[0m")
  expect_output(bash_run(red), "\033[31mred\033[0m", fixed = TRUE)
})
