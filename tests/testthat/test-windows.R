# Finding bash on Windows only looks at files, so these run anywhere.
fake_bash <- function(...) {
  path <- file.path(...)
  dir.create(dirname(path), recursive = TRUE, showWarnings = FALSE)
  file.create(path)
  path
}
local_folder <- function(env = parent.frame()) {
  normalizePath(withr::local_tempdir(.local_envir = env), winslash = "/")
}

test_that("bash_in() finds the real bash behind Git's wrapper, and in install folders", {
  dir <- local_folder()
  real <- fake_bash(dir, "Git", "usr/bin/bash.exe")
  wrapper <- fake_bash(dir, "Git", "bin/bash.exe")
  expect_equal(bash_in(file.path(dir, "Git")), real)
  expect_equal(bash_in(wrapper), real)
  expect_equal(bash_in(real), real)
  cygwin <- fake_bash(dir, "cygwin64", "bin/bash.exe")
  expect_equal(bash_in(file.path(dir, "cygwin64")), cygwin)
  expect_equal(bash_in(cygwin), cygwin)
  expect_equal(bash_in(dir), "")
  expect_equal(bash_in(file.path(dir, "nowhere")), "")
  expect_equal(bash_in(""), "")
})

test_that("Git's folder comes from git on the PATH, then the usual places", {
  dir <- local_folder()
  real <- fake_bash(dir, "Git", "usr/bin/bash.exe")
  first <- function(git) Filter(nzchar, vapply(git_folders(git, character()), bash_in, ""))[[1]]
  expect_equal(first(file.path(dir, "Git", "cmd", "git.exe")), real)
  expect_equal(first(file.path(dir, "Git", "mingw64", "bin", "git.exe")), real)
  expect_equal(git_folders("", c("C:/Program Files", "D:/Programs")), c("C:/Program Files/Git", "D:/Programs/Git"))
})

test_that("WSL's bash doesn't count, on the PATH or by name", {
  expect_equal(
    path_bashes("C:\\Windows\\system32;C:\\Windows\\System32\\;C:\\msys64\\usr\\bin;C:\\Users\\me\\AppData\\Local\\Microsoft\\WindowsApps"),
    "C:\\msys64\\usr\\bin/bash.exe"
  )
  expect_error(windows_bash("C:\\Windows\\System32\\bash.exe"), "can't use WSL's bash.*Git for Windows")
  expect_equal(windows_bash("D:/my/bash.exe"), "D:/my/bash.exe")
})

test_that("Rtools folders come newest first, where its variables say before the usual place", {
  expect_equal(
    rtools_folders(
      c(PATH = "x", RTOOLS44_HOME = "D:/rt44", RTOOLS45_HOME = "D:/rt45"),
      c("C:/rtools43", "C:/rtools44")
    ),
    c("D:/rt45", "D:/rt44", "C:/rtools44", "C:/rtools43")
  )
})

test_that("bash's HOME is the user's own folder, unless HOME was set to something else", {
  me <- "C:\\Users\\me"
  expect_equal(windows_home("C:/Users/me/Documents", "C:\\Users\\Me\\Documents", me), c(HOME = me))
  expect_equal(windows_home("", "", me), c(HOME = me))
  expect_null(windows_home("D:\\home", "C:\\Users\\me\\Documents", me))
  expect_null(windows_home("D:\\home", "", me))
  expect_null(windows_home("", "", ""))
})

# What conch does differently on Windows, tried with this system's bash.
test_that("a session killed the Windows way takes its background jobs along", {
  local_fresh_sessions("bash")
  if (!is_windows()) {
    withr::local_options(conch.bash = Sys.which("bash")[[1]])
    local_mocked_bindings(is_windows = function() TRUE)
  }
  expect_equal(bash_run(c("printf 'one\\r\\ntwo\\r\\n'", "echo three"), intern = TRUE), c("one", "two", "three"))
  pid <- bash_run("echo $$", intern = TRUE)
  group <- the$bash_groups$default
  expect_equal(readLines(group$file), pid)
  bash_run("sleep 60 & bgpid=$!", intern = TRUE)
  bg <- bash_get("bgpid")
  running <- function() {
    is.null(attr(bash_run(paste("kill -0", bg), session = "other", intern = TRUE), "status"))
  }
  expect_true(running())
  kill_bash_group("default")
  for (i in 1:20) if (!running()) break else Sys.sleep(0.1)
  expect_false(running())
  expect_false(file.exists(group$file))
  bash_restart()
  expect_equal(bash_run("echo again", intern = TRUE), "again")
})

test_that("on Windows, bash finds its own programs and the user's folder", {
  skip_on_os(c("mac", "linux", "solaris"))
  local_fresh_sessions("bash")
  # (Windows has a `find` and a `sort` of its own)
  expect_match(bash_run("type -P find sort", intern = TRUE), "^/usr/bin/(find|sort)$")
  expect_match(bash_run("uname -s", intern = TRUE), "^(MINGW|MSYS|CYGWIN)")
  expect_equal(bash_run("cygpath -m ~", intern = TRUE), forward_slashes(Sys.getenv("USERPROFILE")))
  # R and bash can hand each other files
  file <- temp_path("conch-test")
  withr::defer(unlink(file))
  bash_run(paste("echo hello >", sh_quote(file)))
  expect_equal(readLines(file), "hello")
})

test_that("on Windows, Git's bash finds the git it comes with, as Git Bash does", {
  skip_on_os(c("mac", "linux", "solaris"))
  local_fresh_sessions("bash")
  root <- dirname(dirname(dirname(shell_path("bash"))))
  skip_if(!file.exists(file.path(root, "cmd", "git.exe")), "this isn't Git's bash")
  withr::local_envvar(MSYSTEM = NA)
  # (in mingw64 or ucrt64, say, not the wrapper in cmd that's on Windows's PATH)
  git <- bash_run("type -P git", intern = TRUE)
  expect_match(git, "^/[a-z0-9]+/bin/git$")
  expect_equal(bash_run("echo $MSYSTEM", intern = TRUE), toupper(strsplit(git, "/")[[1]][2]))
})

test_that("on Windows, bash works in characters, not bytes, unless a locale is set", {
  skip_on_os(c("mac", "linux", "solaris"))
  local_fresh_sessions("bash")
  withr::local_envvar(LC_ALL = NA, LC_CTYPE = NA, LANG = NA)
  expect_equal(bash_run("x='héllo ✓'; echo ${#x} ${x:1:1}", intern = TRUE), "7 é")
  expect_equal(bash_run("echo 'héllo' | grep -c '^h.llo$'", intern = TRUE), "1")
  withr::local_envvar(LANG = "en_US.UTF-8")
  bash_restart()
  expect_equal(bash_run("echo $LANG", intern = TRUE), "en_US.UTF-8")
})
