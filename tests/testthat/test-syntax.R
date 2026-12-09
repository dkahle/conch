# conch's grammars for pandoc's highlighter. These need pandoc, but not Lean
# or M2.

# The lines of `code` as pandoc colors them in a `lang` code block, with
# `grammar`: each token it picks out is a <span class="..."> of pandoc's
# token classes (kw for a keyword, co for a comment, and so on).
highlight <- function(code, lang, grammar) {
  skip_if_not_installed("rmarkdown")
  skip_if_not(rmarkdown::pandoc_available("2.0"), "pandoc isn't available")
  md <- withr::local_tempfile(fileext = ".md")
  html <- withr::local_tempfile(fileext = ".html")
  writeLines(enc2utf8(c(paste0("```", lang), code, "```")), md, useBytes = TRUE)
  rmarkdown::pandoc_convert(
    md, to = "html", from = "markdown", output = html,
    options = c("--syntax-definition", grammar)
  )
  out <- readLines(html, encoding = "UTF-8")
  # Each line of code is <span id="cb1-N"><a ...></a>...</span>.
  out <- out[grepl('<a href="#cb1-[0-9]+"', out)]
  out <- sub('^.*?<a href="#cb1-[0-9]+"[^>]*></a>', "", out, perl = TRUE)
  out <- sub("</span>(</code></pre></div>)?$", "", out)
  entities <- c("&#39;" = "'", "&quot;" = '"', "&lt;" = "<", "&gt;" = ">", "&amp;" = "&")
  for (e in names(entities)) out <- gsub(e, entities[[e]], out, fixed = TRUE)
  out
}

test_that("lean_syntax() gives the Lean grammar", {
  expect_true(file.exists(lean_syntax()))
  expect_equal(basename(lean_syntax()), "lean.xml")
})

test_that("the Lean grammar colors Lean's words, comments and literals", {
  code <- c(
    "/-- The square of `n`. -/",
    "def sq (n : Nat) : Nat := n * n",
    "#eval sq 12",
    "-- 144",
    "/- a /- nested -/ comment, def -/ #check sq",
    "theorem t (p q : Prop) (h : p ∧ q) : q ∧ p := by",
    "  constructor",
    "  · exact h.right",
    "  · exact h.left",
    "@[simp] theorem later : sq 3 = 9 := sorry",
    "example (x1 : ℕ) (h' : x1 = 2) : ∀ y, y = 0x1F ∨ y = 1.5 := by simp [h'] at h'",
    "#eval \"a\\n\" ++ toString 'c' ++ toString true"
  )
  expect_equal(highlight(code, "lean", lean_syntax()), c(
    '<span class="do">/-- The square of `n`. -/</span>',
    '<span class="kw">def</span> sq (n : <span class="dt">Nat</span>) : <span class="dt">Nat</span> := n * n',
    '<span class="pp">#eval</span> sq <span class="dv">12</span>',
    '<span class="co">-- 144</span>',
    '<span class="co">/- a /- nested -/ comment, def -/</span> <span class="pp">#check</span> sq',
    '<span class="kw">theorem</span> t (p q : <span class="dt">Prop</span>) (h : p ∧ q) : q ∧ p := <span class="kw">by</span>',
    '  <span class="fu">constructor</span>',
    # (a dot joins words: the right and left here aren't the tactics)
    '  · <span class="fu">exact</span> h.right',
    '  · <span class="fu">exact</span> h.left',
    '<span class="at">@[simp]</span> <span class="kw">theorem</span> later : sq <span class="dv">3</span> = <span class="dv">9</span> := <span class="al">sorry</span>',
    paste0(
      '<span class="kw">example</span> (x1 : <span class="dt">ℕ</span>) (h\' : x1 = <span class="dv">2</span>) : ',
      '<span class="kw">∀</span> y, y = <span class="bn">0x1F</span> ∨ y = <span class="fl">1.5</span> := ',
      '<span class="kw">by</span> <span class="fu">simp</span> [h\'] <span class="kw">at</span> h\''
    ),
    paste0(
      '<span class="pp">#eval</span> <span class="st">"a</span><span class="sc">\\n</span><span class="st">"</span> ++ ',
      'toString <span class="ch">\'c\'</span> ++ toString <span class="cn">true</span>'
    )
  ))
})

test_that("the Lean grammar colors lean4 code blocks too", {
  expect_equal(
    highlight("#eval sq 4", "lean4", lean_syntax()),
    '<span class="pp">#eval</span> sq <span class="dv">4</span>'
  )
})

test_that("Quarto colors Lean with the grammar", {
  skip_on_cran()
  skip_if(!nzchar(Sys.which("quarto")), "Quarto is not installed")
  dir <- withr::local_tempdir()
  file.copy(lean_syntax(), dir)
  withr::local_dir(dir)
  writeLines(c(
    "---", "syntax-definitions:", "  - lean.xml", "---", "",
    "```lean", "def sq (n : Nat) : Nat := n * n", "```"
  ), "lean.qmd")
  # (to LaTeX, which colors with the same grammar, so the test doesn't
  # depend on Quarto's cache of compiled HTML themes)
  out <- suppressWarnings(system2(
    "quarto", c("render", "lean.qmd", "--to", "latex"),
    stdout = TRUE, stderr = TRUE
  ))
  expect_null(attr(out, "status"), info = paste(out, collapse = "\n"))
  tex <- paste(readLines("lean.tex", encoding = "UTF-8"), collapse = "\n")
  expect_match(tex, "\\KeywordTok{def}", fixed = TRUE)
  expect_match(tex, "\\DataTypeTok{Nat}", fixed = TRUE)
})
