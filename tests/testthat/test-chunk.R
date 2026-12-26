# run_chunk() asks the editor for its document through rstudioapi; these tests stand in for
# that, with the cursor in the line that has "<>" in it.
in_editor <- function(text, path = "", env = parent.frame()) {
  lines <- unlist(strsplit(text, "\n", fixed = TRUE))
  row <- grep("<>", lines, fixed = TRUE)
  lines[row] <- sub("<>", "", lines[row], fixed = TRUE)
  local_mocked_bindings(
    editor_document = function() list(path = path, lines = lines, row = row), .env = env
  )
}

run_at <- function(text, ...) {
  in_editor(text, ...)
  paste(capture.output(run_chunk()), collapse = "\n")
}

test_that("the chunk at the cursor is the one whose lines the cursor is in", {
  lines <- c(
    "text", "```{zsh a}", "echo a", "```", "text", "  ```{bash}", "  echo b", "  ```",
    "````{verbatim}", "```{zsh}", "echo c", "```", "````", "```r", "x", "```", "```{zsh}", "echo d"
  )
  at <- function(row) chunk_at(lines, row)
  for (row in 2:4) expect_equal(at(row), lines[2:4])
  for (row in 6:8) expect_equal(at(row), lines[6:8])
  for (row in 9:13) expect_equal(at(row), lines[9:13])
  # a chunk that isn't finished runs to the end
  expect_equal(at(18), c("```{zsh}", "echo d", "```"))
  for (row in c(1, 5, 14:16)) expect_null(at(row))
  expect_null(chunk_at(character(), 1))
})

test_that("run_chunk() runs the chunk at the cursor in its session", {
  local_fresh_sessions("bash")
  expect_equal(run_at("```{bash}\nx=5<>\necho $x\n```\n\n```{bash}\necho no\n```"), "5")
  expect_equal(bash_run("echo $x", intern = TRUE), "5")
  expect_equal(run_at("  ```{bash<>, session = 'other'}\n  echo \"x is $x\"\n  ```"), "x is ")
  expect_equal(run_at("```{bash}\nx=6<>\n```"), "")
  # without a newline at the end, the prompt would follow the output on its line
  expect_equal(run_at("```{bash}\nprintf '%s, no newline' $x<>\n```"), "6, no newline")
  expect_match(run_at("```{bash}\n#| eval: false\nx=7<>\n```"), "doesn't run")
  expect_equal(bash_run("echo $x", intern = TRUE), "6")
  # nothing of it is left over
  expect_false(in_rstudio_chunk())
  expect_match(knit_text("```{bash}\necho $x\n```"), "## 6")
})

test_that("run_chunk() has the options a render would have", {
  local_fresh_sessions("bash")
  dir <- withr::local_tempdir()
  withr::local_dir(withr::local_tempdir())
  here <- getwd()
  # those that a setup chunk has set, and R code, too
  old <- knitr::opts_chunk$get("session")
  knitr::opts_chunk$set(session = "ours")
  withr::defer(knitr::opts_chunk$set(session = old))
  hooks <- knitr::opts_hooks$get()
  expect_equal(run_at("```{bash a, cache = 1 < 2}\n#| results: hold\ny=1<>\n```"), "")
  expect_equal(bash_run("echo $y", session = "ours", intern = TRUE), "1")
  expect_length(list.files(), 0)
  expect_equal(knitr::opts_hooks$get(), hooks)
  # a session starts in the document's folder
  local_fresh_sessions("bash")
  expect_equal(run_at("```{bash}\nbasename \"$PWD\"<>\n```", file.path(dir, "a.qmd")), basename(dir))
  expect_equal(getwd(), here)
})

test_that("a chunk that fails shows its output, then the error", {
  local_fresh_sessions("bash")
  in_editor("```{bash}\necho before<>\n(exit 3)\n```")
  expect_output(expect_error(run_chunk(), "^bash exited with status 3$"), "^before$")
  expect_false(in_rstudio_chunk())
  expect_true(knitr::opts_chunk$get("error"))
  expect_equal(run_at("```{bash}\n#| error: true\necho before<>\n(exit 3)\n```"), "before")
  in_editor("```{bash}\necho '<>\n```")
  expect_error(run_chunk())
})

test_that("run_chunk() says what it can't run", {
  in_editor("text<>\n\n```{bash}\necho a\n```")
  expect_error(run_chunk(), "isn't in a chunk")
  in_editor("```{r}\n1 + 1<>\n```")
  expect_error(run_chunk(), "language is R, which conch doesn't run; the editor itself does")
  in_editor("```{sql}\nselect 1<>\n```")
  expect_error(run_chunk(), "language is sql, which conch doesn't run$")
})

test_that("run_chunk() needs an editor", {
  skip_if_not_installed("rstudioapi")
  skip_if(rstudioapi::isAvailable())
  expect_error(run_chunk(), "in Positron's or RStudio's editor")
})

test_that("run_chunk() asks the editor for the document as it is now", {
  skip_if_not_installed("rstudioapi")
  at <- rstudioapi::document_position(2, 4)
  context <- list(
    id = "1", path = "~/a.qmd", contents = c("```{zsh}", "echo", "```"),
    selection = list(list(range = rstudioapi::document_range(at, at), text = ""))
  )
  local_mocked_bindings(
    isAvailable = function(...) TRUE, getSourceEditorContext = function(...) context,
    .package = "rstudioapi"
  )
  expect_equal(
    editor_document(), list(path = path.expand("~/a.qmd"), lines = context$contents, row = 2)
  )
  context$path <- ""
  expect_equal(editor_document()$path, "")
  context <- NULL
  expect_error(editor_document(), "no document in the editor")
})

test_that("a figure shows as a plot, and a recording in the viewer", {
  skip_if_not_installed("png")
  file <- withr::local_tempfile(fileext = ".png")
  grDevices::png(file, 60, 40)
  grid::grid.rect(gp = grid::gpar(fill = "red"))
  grDevices::dev.off()
  copy <- function(ext) {
    to <- withr::local_tempfile(fileext = ext, .local_envir = parent.frame())
    file.copy(file, to)
    to
  }
  grDevices::pdf(NULL)
  withr::defer(grDevices::dev.off())
  seen <- NULL
  withr::local_options(viewer = function(url, ...) seen <<- readLines(url))
  picture <- copy(".png")
  show_piece(knitr::include_graphics(picture))
  expect_s3_class(grid::grid.get("raster", grep = TRUE), "rastergrob")
  expect_null(seen)
  expect_false(file.exists(picture))
  show_piece(knitr::include_graphics(copy(".gif")))
  expect_match(seen, "<img src='data:image/gif;base64,", fixed = TRUE)
  withr::local_options(viewer = NULL)
  expect_output(show_piece(knitr::include_graphics(copy(".gif"))), "The picture is in .*html")
})

test_that("run_chunk() records a tape, and shows only the recording", {
  local_fake_vhs()
  withr::local_dir(withr::local_tempdir())
  seen <- NULL
  withr::local_options(viewer = function(url, ...) seen <<- readLines(url))
  tape <- "```{vhs demo}\nType \"a\"\nSleep 500ms<>\nEnter\n```"
  expect_equal(run_at(tape), "")
  expect_match(seen, "<img src='data:image/gif;base64,", fixed = TRUE)
  expect_length(dir(), 0)
  expect_match(run_at(sub("demo", "demo, eval=FALSE", tape)), "doesn't run")
  expect_error(run_at("```{vhs}\nBogus<>\n```"), "vhs can't read the tape")
})

test_that("a figure from a chunk is drawn, large enough for its pane", {
  skip_if_not_installed("png")
  local_drawing_octave()
  size <- NULL
  local_mocked_bindings(show_picture = function(file) size <<- dim(png::readPNG(file))[1:2])
  expect_equal(run_at("```{octave, fig.width = 6, fig.height = 4}\nplot(1:3)<>\nx = 2\n```"), "x = 2")
  expect_equal(size, c(4, 6) * 192)
})
