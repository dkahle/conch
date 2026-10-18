# Finding a kernel only looks at files, so these run without one.

fake_kernel <- function(path) {
  dir.create(dirname(path), recursive = TRUE, showWarnings = FALSE)
  file.create(path)
  path
}

test_that("an app bundle or install directory names the kernel inside it", {
  dir <- withr::local_tempdir()
  app <- file.path(dir, "Wolfram.app")
  kernel <- fake_kernel(file.path(app, "Contents/MacOS/WolframKernel"))
  expect_equal(kernel_in(app), kernel)
  expect_equal(kernel_in(kernel), kernel)
  engine <- file.path(dir, "Wolfram Engine.app")
  kernel <- fake_kernel(file.path(engine, "Contents/Resources/Wolfram Player.app/Contents/MacOS/WolframKernel"))
  expect_equal(kernel_in(engine), kernel)
  install <- file.path(dir, "Mathematica", "14.1")
  kernel <- fake_kernel(file.path(install, "Executables/WolframKernel"))
  expect_equal(kernel_in(install), kernel)
  expect_equal(kernel_in(file.path(dir, "nowhere")), "")
  expect_equal(kernel_in(file.path(dir, "Mathematica")), "")
})

test_that("macOS apps are Wolfram, then Mathematica, then the rest, never Player or WolframScript", {
  dir <- withr::local_tempdir()
  for (app in c("Wolfram Engine.app", "Mathematica.app", "Wolfram Player.app", "WolframScript.app", "Wolfram.app", "Safari.app")) {
    dir.create(file.path(dir, app))
  }
  expect_equal(basename(mac_kernels(dir)), c("Wolfram.app", "Mathematica.app", "Wolfram Engine.app"))
})

test_that("Linux-style installs come newest version first", {
  dir <- withr::local_tempdir()
  for (v in c("9.0", "14.1", "14.0", "notes")) dir.create(file.path(dir, "Mathematica", v), recursive = TRUE)
  expect_equal(basename(unix_kernels(dir)), c("14.1", "14.0", "9.0"))
})

test_that("WolframScript's kernel comes from its environment variable, then its config", {
  dir <- withr::local_tempdir()
  conf <- file.path(dir, "WolframScript.conf")
  writeLines(c("# settings", 'WOLFRAMSCRIPT_KERNELPATH="/opt/k/WolframKernel"'), conf)
  expect_equal(wolframscript_kernels("", conf), "/opt/k/WolframKernel")
  expect_equal(wolframscript_kernels("/env/WolframKernel", conf), c("/env/WolframKernel", "/opt/k/WolframKernel"))
  expect_equal(wolframscript_kernels("", file.path(dir, "missing.conf")), character())
})

test_that("options(conch.mathematica) can name an app bundle", {
  dir <- withr::local_tempdir()
  app <- file.path(dir, "Wolfram Engine.app")
  kernel <- fake_kernel(file.path(app, "Contents/Resources/Wolfram Player.app/Contents/MacOS/WolframKernel"))
  withr::local_options(conch.mathematica = app)
  expect_equal(shell_path("mathematica"), kernel)
  expect_equal(shell_path("mathematica", "/some/WolframKernel"), "/some/WolframKernel")
})
