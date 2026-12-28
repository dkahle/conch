# Render one of the example documents to GitHub markdown; return the markdown.
render_example <- function(name, env = parent.frame()) {
  dir <- withr::local_tempdir(.local_envir = env)
  file.copy(system.file("examples", paste0(name, ".qmd"), package = "conch"), dir)
  withr::local_dir(dir, .local_envir = env)
  out <- suppressWarnings(system2(
    "quarto", c("render", paste0(name, ".qmd"), "--to", "gfm"),
    stdout = TRUE, stderr = TRUE
  ))
  # (Quarto's own messages say why a render failed)
  expect_null(attr(out, "status"), info = paste(out, collapse = "\n"))
  paste(readLines(paste0(name, ".md")), collapse = "\n")
}

test_that("the demo renders with Quarto, with state carried across chunks", {
  skip_if_no_zsh()
  skip_if_no_quarto()
  md <- render_example("demo")
  expect_match(md, "HELLO FROM CONCH!", fixed = TRUE)
  expect_match(md, "this shell is in /tmp.", fixed = TRUE)
  expect_match(md, "1: apple fig", fixed = TRUE)
  expect_match(md, "3: apple fig", fixed = TRUE)
  expect_match(md, "tick 2", fixed = TRUE)
  expect_match(md, "the count is 2.", fixed = TRUE)
})

test_that("the bash example renders with Quarto", {
  skip_if_no_shell("bash")
  skip_if_no_quarto()
  md <- render_example("bash")
  expect_match(md, "HELLO FROM CONCH!", fixed = TRUE)
  expect_match(md, "this shell is in /tmp.", fixed = TRUE)
  expect_match(md, "3: apple fig", fixed = TRUE)
  expect_match(md, "bash: line 2: no_such_command: command not found", fixed = TRUE)
  expect_match(md, "still here: conch", fixed = TRUE)
})

test_that("the fish example renders with Quarto", {
  skip_if_no_shell("fish")
  skip_if_no_quarto()
  md <- render_example("fish")
  expect_match(md, "HELLO FROM CONCH!", fixed = TRUE)
  expect_match(md, "this shell is in /tmp.", fixed = TRUE)
  expect_match(md, "3: apple fig", fixed = TRUE)
  expect_match(md, "fish (line 2):", fixed = TRUE)
  expect_match(md, "still here: conch", fixed = TRUE)
})

test_that("when R exits, a bash session's background jobs end too", {
  skip_if_no_shell("bash")
  skip_on_cran()
  skip_if_no_installed_conch()
  script <- withr::local_tempfile(fileext = ".R")
  writeLines(c(
    "library(conch)",
    'bash_run("sleep 300 & bgpid=$!", intern = TRUE)',
    'cat("pid", bash_get("bgpid"))'
  ), script)
  out <- system2(file.path(R.home("bin"), "Rscript"), shQuote(script), stdout = TRUE)
  bg <- sub(".*pid ", "", out[length(out)])
  expect_match(bg, "^[0-9]+$")
  local_fresh_sessions("bash")
  running <- function() is.null(attr(bash_run(paste("kill -0", bg), intern = TRUE), "status"))
  for (i in 1:20) if (!running()) break else Sys.sleep(0.1)
  expect_false(running())
})

test_that("the Mathematica example renders with Quarto", {
  skip_if_no_wolfram()
  skip_if_no_quarto()
  md <- render_example("mathematica")
  expect_match(md, "{2, 5, 10, 17, 26}", fixed = TRUE)
  expect_match(md, "f[10] is 101", fixed = TRUE)
  expect_match(md, "362880", fixed = TRUE)
  expect_match(md, "\\sqrt{3}", fixed = TRUE)
  expect_match(md, "Power::infy:", fixed = TRUE)
  expect_match(md, "ToExpression::sntx", fixed = TRUE)
  fig <- regmatches(md, regexpr("mathematica_files/[^)\" ]+[.]png", md))
  expect_length(fig, 1)
  expect_true(file.exists(fig))
})

test_that("the Macaulay2 example renders with Quarto", {
  skip_if_no_m2()
  skip_if_no_quarto()
  md <- render_example("macaulay2")
  expect_match(md, "o3 = {ideal (y, x), ideal (z, x), ideal (z, y)}", fixed = TRUE)
  expect_match(md, "o4 = 2", fixed = TRUE)
  expect_match(md, "o7 = 6", fixed = TRUE)
  expect_match(md, "x^3+3*x^2*y+3*x*y^2+y^3", fixed = TRUE)
  expect_match(md, "\\begin{array}{ccc} y\\,z&x\\,z&x\\,y \\end{array}", fixed = TRUE)
  expect_match(md, "stdio:3:1:[^\n]*--back trace--")
})

test_that("the Singular example renders with Quarto", {
  skip_if_no_singular()
  skip_if_no_quarto()
  md <- render_example("singular")
  # (output is an indented block)
  expect_match(md, "g[1]=y2-xz\n    g[2]=xy-z2\n    g[3]=x2-yz", fixed = TRUE)
  expect_match(md, "_[2]=x+y+z", fixed = TRUE)
  expect_match(md, "_[1]=y4-5y2+4", fixed = TRUE)
  expect_match(md, "error occurred in or before STDIN line 3: `ideal h = std(ii);`", fixed = TRUE)
})

test_that("the Ruby example renders with Quarto", {
  skip_if_no_driver("ruby")
  skip_if_no_quarto()
  md <- render_example("ruby")
  # (output is an indented block)
  expect_match(md, "\n    55\n", fixed = TRUE)
  expect_match(md, "    conch   ======\n    whelk   ====\n    cowrie  =\n", fixed = TRUE)
  expect_match(md, "\n    \"cowrie\"\n", fixed = TRUE)
  expect_match(md, "\n    4 shells\n", fixed = TRUE)
  expect_match(md, "-e:3:in .*undefined method [`']/' for nil.*[(]NoMethodError[)]\n.*from -e:8:in ")
  expect_match(md, "from -e:3:in [`']<main>'", perl = TRUE)
  expect_no_match(md, "\n *never shown *\n")
})

test_that("the Node example renders with Quarto", {
  skip_if_no_driver("node")
  skip_if_no_quarto()
  md <- render_example("node")
  # (output is an indented block)
  expect_match(md, "    [ 'conch', 'whelk', 'cowrie' ]\n", fixed = TRUE)
  expect_match(md, "\n    44\n", fixed = TRUE)
  expect_match(md, "    whelk   ==========\n    cowrie  ====\n", fixed = TRUE)
  expect_match(md, "\n    'slept'\n", fixed = TRUE)
  expect_match(md, "\n    first\n    later\n", fixed = TRUE)
  expect_match(md, "\n    3 shells\n", fixed = TRUE)
  expect_no_match(md, "\n    3\n", fixed = TRUE)
  expect_match(md, "    'CONCH'\n", fixed = TRUE)
  expect_match(md, paste0(
    "    Uncaught TypeError: Cannot read properties of undefined (reading 'toUpperCase')\n",
    "        at longest ([eval]:3:20)\n        at [eval]:8:1\n"
  ), fixed = TRUE)
  expect_no_match(md, "\n *never shown *\n")
})

test_that("the Sage example renders with Quarto", {
  skip_if_no_driver("sage")
  skip_if_no_quarto()
  md <- render_example("sage")
  # (output is an indented block)
  expect_match(md, "\n    [(1, 18), (6, 17), (10, 15)]\n", fixed = TRUE)
  expect_match(md, "$$\n\\left(\\begin{array}{rrr} 9 & -36 & 30", fixed = TRUE)
  expect_match(md, "  File \"<stdin>\", line 6, in <module>\n", fixed = TRUE)
  expect_match(md, "ZeroDivisionError: rational division by zero", fixed = TRUE)
  figs <- regmatches(md, gregexpr("sage_files/[^)\" ]+[.]png", md))[[1]]
  expect_length(unique(figs), 2)
  expect_true(all(file.exists(figs)))
})

test_that("the GAP example renders with Quarto", {
  skip_if_no_driver("gap")
  skip_if_no_quarto()
  md <- render_example("gap")
  # (output is an indented block)
  expect_match(md, "\n    24\n", fixed = TRUE)
  expect_match(md, "\n    X.2     3 -1 -1  .  1", fixed = TRUE)
  expect_match(md, "[ [ 1, 1 ], [ 2, 9 ], [ 3, 8 ], [ 4, 6 ] ]", fixed = TRUE)
  expect_match(md, "\n    43252003274489856000\n", fixed = TRUE)
  expect_match(md, "Error, Variable: 'hh' must have a value\n", fixed = TRUE)
  expect_match(md, "at *stdin*:3\n", fixed = TRUE)
})

test_that("the Lean example renders with Quarto", {
  skip_if_no_lean()
  skip_if_no_quarto()
  md <- render_example("lean")
  # (output is an indented block)
  expect_match(md, "\n    144\n", fixed = TRUE)
  expect_match(md, "{ x := 4, y := 6 }", fixed = TRUE)
  expect_match(md, "    case left\n    p q : Prop\n    hp : p\n    hq : q\n    ⊢ q", fixed = TRUE)
  expect_match(md, "<stdin>:1:25: error: Tactic `decide` proved that the proposition", fixed = TRUE)
  expect_match(md, "\n    9$")
})

test_that("the MATLAB example renders with Quarto", {
  skip_if_no_matlab()
  skip_if_no_quarto()
  md <- render_example("matlab")
  expect_match(md, "ans =[\\s%]+34\n", perl = TRUE)
  expect_match(md, "ans =[\\s%]+28[.]2743\n", perl = TRUE)
  expect_match(md, "areas =[\\s%]+3[.]1416 +12[.]5664 +28[.]2743 +50[.]2655", perl = TRUE)
  expect_match(md, "Warning: Matrix is singular to working precision.", fixed = TRUE)
  expect_match(md, "Error using *", fixed = TRUE)
  expect_no_match(md, "\n *never shown *\n")
  figs <- regmatches(md, gregexpr("matlab_files/[^)\" ]+[.]png", md))[[1]]
  expect_length(unique(figs), 2)
  expect_true(all(file.exists(figs)))
})

test_that("the Octave example renders with Quarto", {
  skip_if_no_quarto()
  local_drawing_octave()
  md <- render_example("octave")
  expect_match(md, "ans = 34\n", fixed = TRUE)
  expect_match(md, "ans = 28.274\n", fixed = TRUE)
  expect_match(md, "areas =\\s+3[.]1416 +12[.]5664 +28[.]2743 +50[.]2655", perl = TRUE)
  expect_match(md, "warning: matrix singular to machine precision", fixed = TRUE)
  expect_match(md, "error: operator *: nonconformant arguments", fixed = TRUE)
  expect_no_match(md, "\n *never shown *\n")
  figs <- regmatches(md, gregexpr("octave_files/[^)\" ]+[.]png", md))[[1]]
  expect_length(unique(figs), 2)
  expect_true(all(file.exists(figs)))
})

test_that("the netcat example renders with Quarto, two zsh sessions talking", {
  skip_if_no_netcat()
  skip_if_no_quarto()
  md <- render_example("netcat")
  expect_match(md, "server got: hello from the client", fixed = TRUE)
  expect_match(md, "client got: hi back from server [0-9]+")
  # two sessions, two shells
  server <- regmatches(md, regexec("server ([0-9]+) is listening", md))[[1]][2]
  client <- regmatches(md, regexec("client ([0-9]+) is connecting", md))[[1]][2]
  expect_false(is.na(server) || is.na(client) || server == client)
})
