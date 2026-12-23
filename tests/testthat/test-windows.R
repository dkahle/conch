# Finding bash and zsh on Windows only looks at files, so these run anywhere.
fake_bash <- function(...) {
  path <- file.path(...)
  dir.create(dirname(path), recursive = TRUE, showWarnings = FALSE)
  file.create(path)
  path
}
local_folder <- function(env = parent.frame()) {
  normalizePath(withr::local_tempdir(.local_envir = env), winslash = "/")
}

test_that("shell_in() finds the real bash behind Git's wrapper, and in install folders", {
  dir <- local_folder()
  real <- fake_bash(dir, "Git", "usr/bin/bash.exe")
  wrapper <- fake_bash(dir, "Git", "bin/bash.exe")
  expect_equal(shell_in(file.path(dir, "Git"), "bash"), real)
  expect_equal(shell_in(wrapper, "bash"), real)
  expect_equal(shell_in(real, "bash"), real)
  cygwin <- fake_bash(dir, "cygwin64", "bin/bash.exe")
  expect_equal(shell_in(file.path(dir, "cygwin64"), "bash"), cygwin)
  expect_equal(shell_in(cygwin, "bash"), cygwin)
  expect_equal(shell_in(dir, "bash"), "")
  expect_equal(shell_in(file.path(dir, "nowhere"), "bash"), "")
  expect_equal(shell_in("", "bash"), "")
})

test_that("Git's folder comes from git on the PATH, then the usual places", {
  dir <- local_folder()
  real <- fake_bash(dir, "Git", "usr/bin/bash.exe")
  first <- function(git) Filter(nzchar, vapply(git_folders(git, character()), shell_in, "", shell = "bash"))[[1]]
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

test_that("zsh comes from the PATH, or from an install folder", {
  dir <- local_folder()
  msys <- fake_bash(dir, "msys64", "usr/bin/zsh.exe")
  expect_equal(shell_in(file.path(dir, "msys64"), "zsh"), msys)
  expect_equal(windows_zsh(file.path(dir, "msys64")), msys)
  expect_equal(windows_zsh(on_path = msys), msys)
  expect_equal(windows_zsh("D:/my/zsh.exe"), "D:/my/zsh.exe")
  local_mocked_bindings(shell_in = function(path, shell) "")
  expect_error(windows_zsh(), "can't find zsh; install MSYS2")
})

test_that("on Windows, ~ can be the user's own folder", {
  dir <- local_folder()
  local_mocked_bindings(is_windows = function() TRUE)
  expect_equal(expand_home("~/no-such/lean.exe", dir), file.path(dir, "no-such/lean.exe"))
  expect_equal(expand_home("~\\no-such", dir), file.path(dir, "no-such"))
  # but Documents, or wherever R says, comes first, and only a ~ counts
  expect_equal(expand_home("~", dir), path.expand("~"))
  expect_equal(expand_home("no~such", dir), "no~such")
  local_mocked_bindings(is_windows = function() FALSE)
  expect_equal(expand_home("~/no-such", dir), path.expand("~/no-such"))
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

# What conch does differently on Windows, for each shell: tried with this
# system's shells, even where they aren't on Windows.
shells <- list(
  bash = list(run = bash_run, get = bash_get, restart = bash_restart),
  zsh = list(run = zsh_run, get = zsh_get, restart = zsh_restart)
)

for (shell in names(shells)) local({
  shell <- shell
  sh <- shells[[shell]]

  test_that(paste("a", shell, "session killed the Windows way takes its background jobs along"), {
    local_fresh_sessions(shell)
    if (!is_windows()) {
      path <- Sys.which(shell)[[1]]
      withr::local_options(conch.bash = path, conch.zsh = path)
      local_mocked_bindings(is_windows = function() TRUE)
    }
    expect_equal(
      sh$run(c("printf 'one\\r\\ntwo\\r\\n'", "echo three"), intern = TRUE),
      c("one", "two", "three")
    )
    pid <- sh$run("echo $$", intern = TRUE)
    group <- the$groups[[shell]]$default
    expect_equal(readLines(group$file), pid)
    sh$run("sleep 60 & bgpid=$!", intern = TRUE)
    bg <- sh$get("bgpid")
    running <- function() {
      is.null(attr(sh$run(paste("kill -0", bg), session = "other", intern = TRUE), "status"))
    }
    expect_true(running())
    kill_group(shell, "default")
    for (i in 1:20) if (!running()) break else Sys.sleep(0.1)
    expect_false(running())
    expect_false(file.exists(group$file))
    sh$restart()
    expect_equal(sh$run("echo again", intern = TRUE), "again")

    # and jobs that are only just starting
    sh$run("pids=; for i in {1..8}; do sleep 60 & pids=\"$pids $!\"; done", intern = TRUE)
    check <- paste0("for p in", sh$get("pids"), "; do kill -0 $p 2>/dev/null && echo $p; done; true")
    kill_group(shell, "default")
    left <- function() sh$run(check, session = "other", intern = TRUE)
    for (i in 1:20) if (!length(left())) break else Sys.sleep(0.1)
    expect_length(left(), 0)
  })

  test_that(paste("on Windows,", shell, "finds its own programs and the user's folder"), {
    skip_on_os(c("mac", "linux", "solaris"))
    local_fresh_sessions(shell)
    # (Windows has a `find` and a `sort` of its own, and Rtools others)
    which <- switch(shell, bash = "type -P", zsh = "whence -p")
    expect_match(sh$run(paste(which, "find sort"), intern = TRUE), "^/usr/bin/(find|sort)$")
    # (another Unix layer's programs wouldn't see this)
    expect_equal(sh$run("export CONCH_E=yes; printenv CONCH_E", intern = TRUE), "yes")
    expect_match(sh$run("uname -s", intern = TRUE), "^(MINGW|MSYS|CYGWIN)")
    expect_equal(sh$run("cygpath -m ~", intern = TRUE), forward_slashes(Sys.getenv("USERPROFILE")))
    # R and the shell can hand each other files
    file <- temp_path("conch-test")
    withr::defer(unlink(file))
    sh$run(paste("echo hello >", sh_quote(file)))
    expect_equal(readLines(file), "hello")
  })

  test_that(paste("on Windows,", shell, "works in characters, not bytes, unless a locale is set"), {
    skip_on_os(c("mac", "linux", "solaris"))
    local_fresh_sessions(shell)
    withr::local_envvar(LC_ALL = NA, LC_CTYPE = NA, LANG = NA)
    expect_equal(sh$run("x='héllo ✓'; echo \"${#x} ${x:1:1}\"", intern = TRUE), "7 é")
    expect_equal(sh$run("echo 'héllo' | grep -c '^h.llo$'", intern = TRUE), "1")
    withr::local_envvar(LANG = "en_US.UTF-8")
    sh$restart()
    expect_equal(sh$run("echo $LANG", intern = TRUE), "en_US.UTF-8")
  })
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
