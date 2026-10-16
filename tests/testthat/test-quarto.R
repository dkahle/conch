test_that("the demo renders with Quarto, with state carried across chunks", {
  skip_on_cran()
  skip_if_no_zsh()
  skip_if(!nzchar(Sys.which("quarto")), "Quarto is not installed")
  skip_if_not_installed("rmarkdown") # Quarto's knitr engine needs it
  # Quarto starts its own R, which has to find an installed copy of conch
  found <- suppressWarnings(system2(
    file.path(R.home("bin"), "Rscript"),
    c("-e", shQuote("cat(requireNamespace('conch', quietly = TRUE))")),
    stdout = TRUE, stderr = FALSE
  ))
  skip_if(!identical(found, "TRUE"), "conch isn't installed where Quarto's R can find it")

  dir <- withr::local_tempdir()
  file.copy(system.file("examples", "demo.qmd", package = "conch"), dir)
  withr::local_dir(dir)
  status <- system2("quarto", c("render", "demo.qmd", "--to", "gfm"), stdout = FALSE, stderr = FALSE)
  expect_equal(status, 0)
  md <- paste(readLines("demo.md"), collapse = "\n")
  expect_match(md, "HELLO FROM CONCH!", fixed = TRUE)
  expect_match(md, "this shell is in /tmp.", fixed = TRUE)
  expect_match(md, "1: apple fig", fixed = TRUE)
  expect_match(md, "3: apple fig", fixed = TRUE)
  expect_match(md, "tick 2", fixed = TRUE)
  expect_match(md, "the count is 2.", fixed = TRUE)
})
