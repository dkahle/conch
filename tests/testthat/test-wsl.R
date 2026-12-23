# Names only, so these run anywhere.
test_that("on Windows, a path that starts with a slash, or WSL's own, is in WSL", {
  local_mocked_bindings(is_windows = function() TRUE)
  yes <- c("/usr/bin/M2", "\\\\wsl.localhost\\Ubuntu\\usr\\bin\\M2", "//wsl$/Ubuntu/usr/bin/M2", "//WSL.LOCALHOST/Debian/opt/M2")
  no <- c("M2", "C:/Macaulay2/bin/M2", "D:\\M2", "//server/share/M2", "//wsl.localhost/Ubuntu", "")
  for (path in yes) expect_true(in_wsl(path), info = path)
  for (path in no) expect_false(in_wsl(path), info = path)
  local_mocked_bindings(is_windows = function() FALSE)
  expect_false(in_wsl("/usr/bin/M2"))
})

test_that("wsl.exe gets the distribution the path names, if any, and Linux's path", {
  expect_equal(wsl_command("/usr/bin/M2", "-q")[-1], c("--exec", "/usr/bin/M2", "-q"))
  expect_equal(
    wsl_command("\\\\wsl.localhost\\Ubuntu\\usr\\bin\\M2", c("-q", "--silent"))[-1],
    c("-d", "Ubuntu", "--exec", "/usr/bin/M2", "-q", "--silent")
  )
  expect_equal(
    wsl_command("//wsl$/Debian/usr/bin/M2", c("wslpath", "-u", "C:/a b"), run = FALSE)[-1],
    c("-d", "Debian", "--exec", "wslpath", "-u", "C:/a b")
  )
})

test_that("without WSL there's no M2 on Windows, and the error says where to get it", {
  local_mocked_bindings(
    is_windows = function() TRUE, m2_in = function(path) "", has_wsl = function() FALSE
  )
  expect_error(m2_path(), "can't find Macaulay2; install it in WSL.*conch.macaulay2")
})

test_that("off Windows, there's no WSL to look in", {
  skip_on_os("windows")
  expect_false(has_wsl())
  expect_equal(wsl_which("sh"), "")
})

# What only a Windows machine with WSL can tell.
skip_if_no_wsl <- function() {
  skip_if(!nzchar(wsl_which("sh")), "no WSL")
}

test_that("Linux programs find Windows's files by the names wsl_path() gives", {
  skip_if_no_wsl()
  dir <- file.path(withr::local_tempdir(), "a späce")
  dir.create(dir)
  file <- file.path(dir, "f.txt")
  writeLines("hello", file)
  seen <- wsl_path(file, "/bin/cat")
  expect_match(seen, "^/.*/a späce/f[.]txt$")
  expect_match(wsl_run(wsl_command("/bin/cat", seen))$stdout, "^hello")
  expect_error(wsl_path("C:/no/such/drive", "//wsl.localhost/NoSuchDistribution/bin/cat"), "WSL can't see the folder C:/no/such")
})

test_that("a program that M2 runs in WSL ends with the session", {
  skip_if_no_wsl()
  local_fresh_sessions("macaulay2")
  skip_if(!in_wsl(shell_path("macaulay2")), "M2 isn't in WSL")
  # (a number no other sleep would have)
  nap <- paste0("sleep 3", Sys.getpid())
  running <- function() {
    res <- wsl_run(wsl_command(shell_path("macaulay2"), c("ps", "-eo", "args"), run = FALSE))
    nap %in% split_lines(res$stdout)
  }
  macaulay2_run(sprintf('run "%s &"', nap), intern = TRUE)
  expect_true(running())
  expect_error(macaulay2_run("while true do null", timeout = 1), "didn't finish within 1 second")
  for (i in 1:20) if (!running()) break else Sys.sleep(0.1)
  expect_false(running())
})
