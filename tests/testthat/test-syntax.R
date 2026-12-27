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
    "#eval (n-1, h.1, x.2.1, (p).1, α1, x₁, 2e3)",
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
    # (only the 1 of n-1 is a number, and no digit of a name is one: pandoc's
    # own Int rule, which the grammar doesn't use, differs on these by version)
    '<span class="pp">#eval</span> (n-<span class="dv">1</span>, h.1, x.2.1, (p).1, α1, x₁, <span class="fl">2e3</span>)',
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

test_that("macaulay2_syntax() gives the Macaulay2 grammar", {
  expect_true(file.exists(macaulay2_syntax()))
  expect_equal(basename(macaulay2_syntax()), "macaulay2.xml")
})

test_that("the Macaulay2 grammar colors M2's words, comments and literals", {
  code <- c(
    "R = QQ[x, y, z];",
    "I = ideal(x*y, y*z, x*z)",
    "-- o2 : Ideal of R",
    "-* a block comment *- betti res I",
    "f = n -> if n < 2 then n else f(n-1); x_1 + x1 + 2.5",
    "s = \"a\\n\" | ///raw \"string\"///",
    "gb(I, Strategy => true)",
    "vars(0..n-1)"
  )
  expect_equal(highlight(code, "macaulay2", macaulay2_syntax()), c(
    # (QQ is a ring, and so a type to M2)
    'R = <span class="dt">QQ</span>[x, y, z];',
    'I = <span class="fu">ideal</span>(x*y, y*z, x*z)',
    '<span class="co">-- o2 : Ideal of R</span>',
    '<span class="co">-* a block comment *-</span> <span class="fu">betti</span> <span class="fu">res</span> I',
    paste0(
      'f = n -> <span class="kw">if</span> n < <span class="dv">2</span> <span class="kw">then</span> n ',
      '<span class="kw">else</span> f(n-<span class="dv">1</span>); x_<span class="dv">1</span> + x1 + ',
      '<span class="fl">2.5</span>'
    ),
    paste0(
      's = <span class="st">"a</span><span class="sc">\\n</span><span class="st">"</span> | ',
      '<span class="st">///raw "string"///</span>'
    ),
    '<span class="fu">gb</span>(I, <span class="cn">Strategy</span> => <span class="cn">true</span>)',
    # (the 0 of 0..n is a number, not 0. and a dot)
    '<span class="fu">vars</span>(<span class="dv">0</span>..n-<span class="dv">1</span>)'
  ))
})

test_that("the Macaulay2 grammar colors m2 code blocks too", {
  expect_equal(
    highlight("codim I", "m2", macaulay2_syntax()),
    '<span class="fu">codim</span> I'
  )
})

test_that("singular_syntax() gives the Singular grammar", {
  expect_true(file.exists(singular_syntax()))
  expect_equal(basename(singular_syntax()), "singular.xml")
})

test_that("the Singular grammar colors Singular's words, comments and literals", {
  code <- c(
    "LIB\"primdec.lib\"; ring r = 0, (x(1..3), y), dp;",
    "ideal i = x2y - 3xy2, 1.5x; // int",
    "/* a comment,",
    "   int */ short = 0; std(i)[1]; mystd = std_1;",
    "proc f(int n) { if (n == 1) { return(\"a\\\"\\\\\" + newline); } }",
    "//   ? `nope` is undefined"
  )
  expect_equal(highlight(code, "singular", singular_syntax()), c(
    paste0(
      '<span class="kw">LIB</span><span class="st">"primdec.lib"</span>; <span class="dt">ring</span> r = ',
      '<span class="dv">0</span>, (x(<span class="dv">1</span>..<span class="dv">3</span>), y), dp;'
    ),
    # (the 2 of x2 is part of a name)
    paste0(
      '<span class="dt">ideal</span> i = x2y - <span class="dv">3</span>xy2, <span class="fl">1.5</span>x; ',
      '<span class="co">// int</span>'
    ),
    '<span class="co">/* a comment,</span>',
    paste0(
      '<span class="co">   int */</span> <span class="va">short</span> = <span class="dv">0</span>; ',
      '<span class="fu">std</span>(i)[<span class="dv">1</span>]; mystd = std_1;'
    ),
    paste0(
      '<span class="kw">proc</span> f(<span class="dt">int</span> n) { <span class="kw">if</span> (n == ',
      '<span class="dv">1</span>) { <span class="kw">return</span>(<span class="st">"a</span>',
      '<span class="sc">\\"\\\\</span><span class="st">"</span> + <span class="va">newline</span>); } }'
    ),
    '<span class="co">//   ? `nope` is undefined</span>'
  ))
})

test_that("mathematica_syntax() gives the Mathematica grammar", {
  expect_true(file.exists(mathematica_syntax()))
  expect_equal(basename(mathematica_syntax()), "mathematica.xml")
})

test_that("the Mathematica grammar colors patterns, slots, comments and strings", {
  code <- c(
    "f[x_] := x^2 + Sin[x]",
    "g[x_Integer, y__, z_., _Real] := {x, y, z}",
    "h[opts:OptionsPattern[]] := a:=b; f::usage",
    "Map[#^2 &, {1, 2}]; #1 + ##2 + #name &",
    "sin[k] + Plot[f[x], {x, 0, 2 Pi}]",
    "(* a (* nested *) comment *) Print[\"a\\n\\\"b\\\" \\[Alpha]\"]",
    "(* {1, 2,",
    "   3} *)"
  )
  expect_equal(highlight(code, "mathematica", mathematica_syntax()), c(
    'f[<span class="at">x_</span>] := x^2 + Sin[x]',
    # (a bare blank, like _Real, isn't a name)
    paste0(
      'g[<span class="at">x_Integer</span>, <span class="at">y__</span>, ',
      '<span class="at">z_.</span>, _Real] := {x, y, z}'
    ),
    # (the colons of := and :: aren't patterns')
    'h[<span class="at">opts</span>:OptionsPattern[]] := a:=b; f::usage',
    paste0(
      'Map[<span class="at">#</span>^2 &, {1, 2}]; <span class="at">#1</span> + ',
      '<span class="at">##2</span> + <span class="at">#name</span> &'
    ),
    # (pandoc's own grammar would color sin, k, f and x as built-in functions,
    # and the brackets too)
    'sin[k] + Plot[f[x], {x, 0, 2 Pi}]',
    paste0(
      '<span class="co">(* a (* nested *) comment *)</span> Print[<span class="st">"a</span>',
      '<span class="sc">\\n\\"</span><span class="st">b</span><span class="sc">\\"</span>',
      '<span class="st"> </span><span class="sc">\\[Alpha]</span><span class="st">"</span>]'
    ),
    '<span class="co">(* {1, 2,</span>',
    '<span class="co">   3} *)</span>'
  ))
})

test_that("the Mathematica grammar colors wolfram and wl code blocks too", {
  for (lang in c("wolfram", "wl")) {
    expect_equal(
      highlight("f[x_] := x", lang, mathematica_syntax()),
      'f[<span class="at">x_</span>] := x'
    )
  }
})

test_that("fish_syntax() gives the fish grammar", {
  expect_true(file.exists(fish_syntax()))
  expect_equal(basename(fish_syntax()), "fish.xml")
})

test_that("the fish grammar colors commands, variables, strings and the rest", {
  code <- c(
    "# a comment",
    "set -gx NAME ~/bin $PATH; set n (count $argv)",
    "if test \"$x\" = 1; and not my-set -- a#b",
    "    echo \"hi $x\\\"\" 'it\\'s' | sort -r >out.txt 2>&1 # note",
    "end",
    "for i in 1 (seq 2); $i --opt=3; end",
    "function greet --description 'Say",
    "hi'",
    "A=1 B=\"x y\" command ls \\",
    "  -l"
  )
  expect_equal(highlight(code, "fish", fish_syntax()), c(
    '<span class="co"># a comment</span>',
    paste0(
      '<span class="bu">set</span> <span class="at">-gx</span> <span class="va">NAME</span> ~/bin ',
      '<span class="va">$PATH</span><span class="op">;</span> <span class="bu">set</span> <span class="va">n</span> ',
      '<span class="va">(</span><span class="bu">count</span> <span class="va">$argv)</span>'
    ),
    paste0(
      '<span class="cf">if</span> <span class="bu">test</span> <span class="st">"</span><span class="va">$x</span>',
      '<span class="st">"</span> = 1<span class="op">;</span> <span class="kw">and</span> <span class="kw">not</span> ',
      # (not the builtin `set`, and no comment)
      '<span class="fu">my-set</span> <span class="at">--</span> a#b'
    ),
    paste0(
      '    <span class="bu">echo</span> <span class="st">"hi </span><span class="va">$x</span><span class="sc">\\"</span>',
      '<span class="st">"</span> <span class="st">\'it</span><span class="sc">\\\'</span><span class="st">s\'</span> ',
      '<span class="op">|</span> <span class="fu">sort</span> <span class="at">-r</span> <span class="op">></span>out.txt ',
      '<span class="op">2>&1</span> <span class="co"># note</span>'
    ),
    '<span class="cf">end</span>',
    paste0(
      '<span class="cf">for</span> <span class="va">i</span> <span class="cf">in</span> 1 <span class="va">(</span>',
      '<span class="fu">seq</span> 2<span class="va">)</span><span class="op">;</span> <span class="va">$i</span> ',
      '<span class="at">--opt</span>=3<span class="op">;</span> <span class="cf">end</span>'
    ),
    '<span class="kw">function</span> <span class="fu">greet</span> <span class="at">--description</span> <span class="st">\'Say</span>',
    '<span class="st">hi\'</span>',
    paste0(
      '<span class="va">A</span><span class="op">=</span>1 <span class="va">B</span><span class="op">=</span>',
      '<span class="st">"x y"</span> <span class="bu">command</span> <span class="fu">ls</span> <span class="sc">\\</span>'
    ),
    '  <span class="at">-l</span>'
  ))
})
