local_wolfram <- function(env = parent.frame()) local_fresh_sessions("mathematica", env)

test_that("wolfram is another name for the mathematica engine", {
  expect_identical(knitr::cache_engines$get("wolfram"), cache_mathematica)
  skip_on_covr() # (it puts counters in the functions)
  expect_identical(body(knitr::knit_engines$get("wolfram")), body(eng_mathematica))
})

test_that("a chunk with a width per figure asks the kernel for the first", {
  opts <- wolfram_opts(list(fig.width = c(4, 6), dpi = 72))
  withr::defer(unlink(opts$figures, recursive = TRUE))
  expect_equal(opts$fig.width, 4)
  expect_match(wl_assoc(opts), '"fig.width" -> 4, "dpi" -> 72|>', fixed = TRUE)
})

test_that("definitions carry over between calls", {
  local_wolfram()
  mathematica_run("f[x_] := x^2; n = 3;")
  expect_equal(mathematica_run("f[n] + 1", intern = TRUE), "10")
})

test_that("each result prints in InputForm by default; a trailing ; hides it", {
  local_wolfram()
  out <- mathematica_run(c("x^2/y", "1 + 1;", '{"a", 1/2}', "Null"), intern = TRUE)
  expect_equal(out, c("x^2/y", '{"a", 1/2}'))
})

test_that("form = 'output' gives the text kernel's 2D layout", {
  local_wolfram()
  expect_equal(mathematica_run("x^2", form = "output", intern = TRUE), c(" 2", "x"))
  withr::local_options(conch.mathematica.form = "output")
  expect_equal(mathematica_run("x^3", intern = TRUE), c(" 3", "x"))
  expect_error(mathematica_run("1", form = "2d"), '"input", "output" or "tex"')
})

test_that("a form wrapper says how a result prints; Out[n] gets what's inside", {
  local_wolfram()
  out <- mathematica_run(c("{{1, 2}, {3, 4}} // MatrixForm", "%[[2, 1]]"), intern = TRUE)
  expect_no_match(out, "MatrixForm", fixed = TRUE)
  expect_true(any(grepl("^1 +2 *$", out)))
  expect_equal(out[length(out)], "3")
  expect_match(paste(mathematica_run("Short[Range[100]]", intern = TRUE), collapse = "\n"), "<<[0-9]+>>")
  out <- mathematica_run(c("x^2 // InputForm", "x^2 // FullForm"), form = "output", intern = TRUE)
  expect_equal(out, c("x^2", "Power[x, 2]"))
  out <- mathematica_run('Print["m = ", MatrixForm[{{1, 2}, {3, 4}}], " and ", x^2]', intern = TRUE)
  expect_no_match(out, "MatrixForm", fixed = TRUE)
  expect_true(any(grepl("^m = .* and x\\^2 *$", out)))
})

test_that("objects a notebook shows as a summary print as one in InputForm", {
  local_wolfram()
  out <- mathematica_run(c(
    "sol = NDSolve[{y'[t] == -y[t], y[0] == 1}, y, {t, 0, 1}]",
    "SparseArray[{1 -> 1}, 10]",
    'Print["y is ", y /. First[sol]]',
    "Round[100 y[1] /. First[sol]]"
  ), intern = TRUE)
  expect_equal(out[1], "{{y -> InterpolatingFunction[{{0., 1.}}, <>]}}")
  expect_match(out[2], "^SparseArray\\[.*<.*\\]$")
  expect_lt(nchar(out[2]), 40)
  expect_equal(out[3], "y is InterpolatingFunction[{{0., 1.}}, <>]")
  expect_equal(out[4], "37")
  out <- mathematica_run(c(
    '{1, <|"k" -> SparseArray[{2 -> 1}, 3]|>}',
    "LinearModelFit[{{1, 2}, {2, 4}, {3, 6}}, x, x]",
    'Dataset[{<|"a" -> 1|>, <|"a" -> 2|>}]',
    "Compile[{x}, x^2]",
    "{1, Dataset[{1, 2}]}"
  ), intern = TRUE)
  expect_length(out, 5)
  expect_match(out[1], '^\\{1, <\\|"k" -> SparseArray\\[[^]]*<[^]]*\\]\\|>\\}$')
  expect_match(out[2], "^FittedModel\\[.*x\\]$")
  expect_equal(out[3], 'Dataset[{<|"a" -> 1|>, <|"a" -> 2|>}]')
  expect_match(out[4], "^CompiledFunction\\[")
  expect_lt(nchar(out[4]), 50)
  expect_equal(out[5], "{1, Dataset[{1, 2}]}")
})

test_that("Print shows strings bare, and output comes in order", {
  local_wolfram()
  out <- mathematica_run(c('Print["x = ", x^2]', "1/0", "2 + 2"), intern = TRUE)
  expect_length(out, 4)
  expect_equal(out[-2], c("x = x^2", "ComplexInfinity", "4"))
  expect_match(out[2], "^Power::infy: Infinite expression .* encountered[.]$")
})

test_that("graphics print as -Graphics- outside knitr", {
  local_wolfram()
  expect_equal(mathematica_run("Plot[x, {x, 0, 1}]", intern = TRUE), "-Graphics-")
})

test_that("graphics inside a result print as -Graphics- outside knitr", {
  local_wolfram()
  out <- mathematica_run(c(
    "{Plot[x, {x, 0, 1}], Plot[x^2, {x, 0, 1}]}",
    'Plot[x, {x, 0, 1}, PlotLegends -> "Expressions"]',
    '<|"g" -> Graph[{1 -> 2}]|>',
    'Print["p = ", Plot[x, {x, 0, 1}]]'
  ), intern = TRUE)
  expect_equal(out, c("{-Graphics-, -Graphics-}", "-Graphics-", '<|"g" -> -Graph-|>', "p = -Graphics-"))
})

test_that("a syntax error stops the run but keeps the session", {
  local_wolfram()
  mathematica_run("kept = 1;")
  out <- mathematica_run(c("before = 1;", "f[x]]", "after = 1;"), intern = TRUE)
  expect_equal(attr(out, "status"), 1L)
  expect_match(paste(out, collapse = "\n"), "ToExpression::sntx", fixed = TRUE)
  expect_equal(mathematica_run("{kept, before, after}", intern = TRUE), "{1, 1, after}")
})

test_that("code that ends unfinished is a syntax error, not a hang", {
  local_wolfram()
  out <- mathematica_run(c("1 + 1", "f[x,"), intern = TRUE, timeout = 30)
  expect_equal(attr(out, "status"), 1L)
  expect_equal(out[1], "2")
  expect_match(paste(out, collapse = "\n"), "Incomplete expression", fixed = TRUE)
})

test_that("Abort[] stops the run; Return, Break and Throw can't escape", {
  local_wolfram()
  out <- mathematica_run(c("Abort[]", "never = 1;"), intern = TRUE)
  expect_equal(attr(out, "status"), 2L)
  expect_true("$Aborted" %in% out)
  expect_equal(mathematica_run("never", intern = TRUE), "never")
  out <- mathematica_run(c("Return[5]", "Break[]", "Throw[1]", 'Throw[2, "tag"]', "3"), intern = TRUE)
  expect_null(attr(out, "status"))
  expect_equal(out[length(out)], "3")
  expect_length(grep("^Throw::nocatch: ", out), 2)
})

test_that("Quit[] ends the session with a clear error; the next call starts fresh", {
  local_wolfram()
  mathematica_run("y = 1;")
  expect_error(mathematica_run("Quit[]"), "mathematica session ended with exit status 0")
  expect_equal(mathematica_run("y", intern = TRUE), "y")
})

test_that("a timeout kills the kernel", {
  local_wolfram()
  expect_error(mathematica_run("Pause[20]", timeout = 1), "within 1 seconds")
})

test_that("sessions are independent", {
  local_wolfram()
  mathematica_run("w = 1;", session = "a")
  expect_equal(mathematica_run("w", session = "b", intern = TRUE), "w")
  expect_equal(mathematica_run("w", session = "a", intern = TRUE), "1")
})

test_that("% and Out[n] refer to the code's own results, across calls too", {
  local_wolfram()
  expect_equal(mathematica_run(c("6 7", "% + 1"), intern = TRUE), c("42", "43"))
  expect_equal(mathematica_run("%% + %", intern = TRUE), "85")
  expect_equal(mathematica_run("x = 5;", intern = TRUE), character())
  expect_equal(mathematica_run("% + 1", intern = TRUE), "6")
})

test_that("Begin[] in one expression decides where the next one's symbols go", {
  local_wolfram()
  mathematica_run(c('Begin["Foo`"];', "fooVal = 1;", "End[];"))
  expect_equal(mathematica_run("Foo`fooVal", intern = TRUE), "1")
  expect_equal(mathematica_run('Names["Global`fooVal"]', intern = TRUE), "{}")
  expect_equal(mathematica_run("$Context", intern = TRUE), '"Global`"')
})

test_that("UTF-8 survives the round trip", {
  local_wolfram()
  s <- "héllo α \U0001F600"
  expect_equal(mathematica_run(sprintf('s = "%s"; StringLength[s]', s), intern = TRUE), "9")
  expect_equal(mathematica_run("Print[s]", intern = TRUE), s)
})

test_that("code that reassigns $Output can't hang the session", {
  local_wolfram()
  out <- mathematica_run(c("$Output = {};", 'Print["hidden"]', "1 + 1"), intern = TRUE)
  expect_equal(out, "2")
})

test_that("mathematica chunks share one kernel, with output after each expression", {
  local_wolfram()
  out <- knit_text(r"---(
```{mathematica}
f[x_] := x^2
f[3]
Print["hi"]
```

```{mathematica}
f[4]
```
)---")
  at <- function(s) regexpr(s, out, fixed = TRUE)
  expect_true(all(diff(c(at("f[3]"), at("(* 9 *)"), at('Print["hi"]'), at("(* hi *)"), at("(* 16 *)"))) > 0))
  expect_match(out, "``` mathematica", fixed = TRUE)
})

test_that("wolfram chunks share the mathematica chunks' kernel", {
  local_wolfram()
  out <- knit_text(r"---(
```{mathematica}
shared = 6 7;
```

```{wolfram}
shared
```
)---")
  expect_match(out, "``` wolfram\nshared\n```\n\n```\n(* 42 *)", fixed = TRUE)
})

test_that("with a comment prefix, output becomes (* *) comments; without, it's bare", {
  expect_equal(wl_comment("10\n"), "(* 10 *)\n")
  expect_equal(wl_comment("a\nb"), "(* a\n   b *)")
  expect_true(output_commented(list(comment = "##")))
  expect_false(output_commented(list(comment = "")))
  expect_false(output_commented(list(comment = NA)))
  expect_false(output_commented(list(comment = "#>", results = "asis")))
  local_wolfram()
  out <- knit_text("```{mathematica, comment=''}\n6 7\n```")
  expect_match(out, "```\n42\n```", fixed = TRUE)
})

test_that("the form chunk option picks InputForm, 2D or TeX", {
  local_wolfram()
  out <- knit_text("```{mathematica, form='output'}\nx^2\n```")
  expect_match(out, "(*  2\n   x *)", fixed = TRUE)
  out <- knit_text("```{mathematica, form='tex', echo=FALSE}\nx^2/2\n```")
  expect_match(out, "$$\n\\frac{x^2}{2}\n$$", fixed = TRUE)
})

test_that("results = 'hold' and echo = FALSE put the output in one piece", {
  local_wolfram()
  held <- knit_text("```{mathematica, results='hold'}\n1 + 1\n2 + 2\n```")
  expect_match(held, "1 + 1\n2 + 2\n```\n\n```\n(* 2\n   4 *)", fixed = TRUE)
  hidden <- knit_text("```{mathematica, echo=FALSE}\n1 + 1\n2 + 2\n```")
  expect_match(hidden, "(* 2\n   4 *)", fixed = TRUE)
})

test_that("a syntax error stops the render unless error = TRUE", {
  local_wolfram()
  expect_error(knit_text("```{mathematica, error=FALSE}\nf[x]]\n```"), "syntax error")
  out <- knit_text("```{mathematica, error=TRUE}\n1 + 1\nf[x]]\n3\n```")
  at <- function(s) regexpr(s, out, fixed = TRUE)
  expect_true(at("(* 2 *)") < at("f[x]]"))
  expect_true(at("f[x]]") < at("ToExpression::sntx"))
  expect_no_match(out, "(* 3 *)", fixed = TRUE)
})

test_that("a graphics result becomes a figure", {
  local_wolfram()
  dir <- withr::local_tempdir()
  out <- knit_text("```{mathematica, fig.width=4}\nPlot[Sin[x], {x, 0, Pi}]\n```", dir)
  fig <- regmatches(out, regexpr("figure/[^)]+[.]png", out))
  expect_length(fig, 1)
  expect_true(file.exists(file.path(dir, fig)))
  expect_no_match(out, "-Graphics-", fixed = TRUE)
})

test_that("a figure is fig.width * dpi pixels wide, as an R plot is", {
  local_wolfram()
  skip_if_not_installed("png")
  dir <- withr::local_tempdir()
  out <- knit_text("```{mathematica, fig.width=4, dpi=144}\nPlot[x, {x, 0, 1}]\n```", dir)
  fig <- regmatches(out, regexpr("figure/[^)\"]+[.]png", out))
  expect_equal(dim(png::readPNG(file.path(dir, fig)))[2], 4 * 144)
})

test_that("a list of graphics makes a figure each; a Grid or Manipulate makes one", {
  local_wolfram()
  skip_if_not_installed("png")
  dir <- withr::local_tempdir()
  out <- knit_text(r"---(
```{mathematica, fig.width=4}
Table[Plot[x^n, {x, 0, 1}], {n, 2}]
Grid[{{Plot[x, {x, 0, 1}], Plot[x^2, {x, 0, 1}]}}]
Manipulate[Plot[a x, {x, 0, 1}], {a, 1, 2}]
```

```{mathematica, fig.width=4, dev='svg'}
Grid[{{Plot[x, {x, 0, 1}], Plot[x^2, {x, 0, 1}]}}]
```

```{mathematica, fig.width=4, dev='pdf'}
Plot[x, {x, 0, 1}, PlotLegends -> "Expressions"]
```
)---", dir)
  expect_no_match(out, "Graphics", fixed = TRUE)
  expect_no_match(out, "-Manipulate-", fixed = TRUE)
  png <- regmatches(out, gregexpr("figure/[^)\"]+[.]png", out))[[1]]
  expect_length(png, 4)
  widths <- vapply(file.path(dir, png), function(f) dim(png::readPNG(f))[2], 1)
  expect_equal(unname(widths), rep(4 * 72, 4), tolerance = 0.02)
  svg <- regmatches(out, regexpr("figure/[^)\"]+[.]svg", out))
  head <- paste(readLines(file.path(dir, svg), n = 5, warn = FALSE), collapse = " ")
  width <- as.numeric(sub('.*<svg[^>]* width="([0-9.]+)pt".*', "\\1", head))
  expect_equal(width, 4 * 72, tolerance = 0.02)
  expect_match(out, "figure/[^)\"]+[.]pdf")
})

test_that("a figure is light even with the front end in dark mode", {
  local_wolfram()
  skip_if_not_installed("png")
  dir <- withr::local_tempdir()
  # (the first chunk puts the front end in dark mode, as a Mac in dark mode
  # does; a Grid then came out dark, while a lone Plot stayed light)
  out <- knit_text(r"---(
```{mathematica}
If[Names["System`LightDark"] =!= {}, UsingFrontEnd[SetOptions[$FrontEndSession, LightDark -> "Dark"]]];
```

```{mathematica, fig.width=4}
Grid[{{Plot[x, {x, 0, 1}], Plot[x^2, {x, 0, 1}]}}]
```
)---", dir)
  fig <- regmatches(out, regexpr("figure/[^)\"]+[.]png", out))
  corner <- png::readPNG(file.path(dir, fig))[1, 1, 1:3]
  expect_gt(min(corner), 0.9)
})

test_that("an SVG figure is fig.width inches wide", {
  local_wolfram()
  dir <- withr::local_tempdir()
  out <- knit_text("```{mathematica, fig.width=4, dev='svg'}\nPlot[x, {x, 0, 1}]\n```", dir)
  fig <- regmatches(out, regexpr("figure/[^)\"]+[.]svg", out))
  svg <- paste(readLines(file.path(dir, fig), n = 5, warn = FALSE), collapse = " ")
  expect_match(svg, '<svg[^>]* width="288pt"')
})

test_that("a PDF figure is fig.width inches wide", {
  local_wolfram()
  dir <- withr::local_tempdir()
  out <- knit_text("```{mathematica, fig.width=4, dev='pdf'}\nPlot[x, {x, 0, 1}]\n```", dir)
  fig <- regmatches(out, regexpr("figure/[^)\"]+[.]pdf", out))
  bytes <- readBin(file.path(dir, fig), "raw", file.size(file.path(dir, fig)))
  pdf <- rawToChar(bytes[bytes != as.raw(0)])
  box <- regmatches(pdf, regexpr("/MediaBox *\\[[^]]*\\]", pdf, useBytes = TRUE))
  expect_length(box, 1)
  expect_equal(as.numeric(strsplit(gsub("[^0-9. ]", "", box), " +")[[1]][4]), 4 * 72)
})

test_that("a cached mathematica chunk still sets up the kernel for later chunks", {
  local_wolfram()
  dir <- withr::local_tempdir()
  doc <- r"---(
```{mathematica, cache=TRUE}
cached = "yes";
$ProcessID
```

```{mathematica}
cached
```
)---"
  first <- knit_text(doc, dir)
  mathematica_restart(NULL) # as if this were a new render
  second <- knit_text(doc, dir)
  pid_line <- regmatches(first, regexpr("\\(\\* [0-9]+ \\*\\)", first))
  expect_match(second, pid_line, fixed = TRUE)
  expect_match(second, '(* "yes" *)', fixed = TRUE)
})
