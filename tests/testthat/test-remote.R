# There's no ssh or docker to test with, so elsewhere.pl stands in for them. It
# stops when conch sends it a path of this side. Sets up its folders, puts it on
# the PATH as `ssh` and `docker`, and returns the folder of the "other side".
local_elsewhere <- function(shell = "bash", ..., env = parent.frame()) {
  skip_on_os("windows")
  skip_if(!nzchar(Sys.which("perl")), "perl is not installed")
  local_fresh_sessions(shell, env = env)
  withr::defer(the$remotes <- list(), envir = env, priority = "last")
  # (beside R's temporary folder, not in it, or its path would be one of this side's)
  dir <- withr::local_tempdir(tmpdir = dirname(tempdir()), .local_envir = env)
  for (d in c("home", "tmp", "bin")) dir.create(file.path(dir, d))
  for (program in c("ssh", "docker", "kubectl")) {
    file <- file.path(dir, "bin", program)
    kind <- if (program == "ssh") "ssh" else "docker"
    writeLines(c("#!/bin/sh", sprintf("exec perl %s %s \"$@\"", shQuote(test_path_full("elsewhere.pl")), kind)), file)
    Sys.chmod(file, "755")
  }
  withr::local_path(file.path(dir, "bin"), .local_envir = env)
  withr::local_envvar(
    ELSEWHERE_DIR = dir,
    ELSEWHERE_LOCAL = paste(c(tempdir(), system.file(package = "conch")), collapse = "\n"),
    ..., .local_envir = env
  )
  dir
}
test_path_full <- function(name) normalizePath(test_path(name))

ssh_to <- function(shell = "bash") c("ssh", "me@cluster.example.edu", shell)

# An error's message, and what went to the console.
said <- function(code) {
  message <- NULL
  console <- capture.output(message <- tryCatch({ code; "no error" }, error = conditionMessage), type = "message")
  list(message = message, console = paste(console, collapse = "\n"))
}

running <- function(pid) tools::pskill(as.integer(pid), 0L)
expect_ended <- function(pid) {
  for (i in 1:50) if (!running(pid)) break else Sys.sleep(0.1)
  expect_false(running(pid))
}

test_that("a bash session runs on the other side, and keeps its state", {
  dir <- local_elsewhere(ELSEWHERE_BANNER = "Welcome to the cluster")
  expect_silent(bash_connect(ssh_to()))
  expect_equal(bash_run("echo $ELSEWHERE; pwd", intern = TRUE), c("ssh", normalizePath(file.path(dir, "home"))))
  bash_run(c("x='héllo ✓'", "f() { echo \"f:$1\"; }", "alias hi='echo alias-ok'"))
  expect_equal(bash_run(c("echo $x", "f a", "hi", "cat", "false"), intern = TRUE), structure(
    c("héllo ✓", "f:a", "alias-ok"), status = 1L
  ))
  expect_equal(
    as.vector(bash_run(c("echo out", "nope_xyz", "echo err >&2"), intern = TRUE)),
    c("out", "bash: line 2: nope_xyz: command not found", "err")
  )
  expect_error(bash_run("exit 3"), "ended with exit status 3")
  expect_equal(bash_get("HOME"), file.path(dir, "home"))
  expect_equal(bash_run("echo ${x-unset} $ELSEWHERE", intern = TRUE), "unset ssh")
  # other sessions stay here, and this one comes back when asked
  expect_equal(bash_run("echo ${ELSEWHERE-here}", session = "other", intern = TRUE), "here")
  bash_connect(NULL)
  expect_equal(bash_run("echo ${ELSEWHERE-here}", intern = TRUE), "here")
})

test_that("a zsh session runs on the other side", {
  local_elsewhere("zsh")
  zsh_connect(c("docker", "run", "-i", "--rm", "img", "zsh"))
  zsh_run(c("typeset -A h=(k 'v ✓')", "typeset -F 2 y=1.5"))
  expect_equal(zsh_run("print $ELSEWHERE; nope_xyz", intern = TRUE), structure(
    c("docker", "zsh:1: command not found: nope_xyz"), status = 127L
  ))
  expect_equal(zsh_get("h"), c(k = "v ✓"))
  expect_equal(zsh_get("y"), 1.5)
  expect_equal(
    command_starts(c("print a", "for i in 1; do", "print $i", "done", "print b"), "zsh", session = "default"),
    list(starts = c(1L, 2L, 5L), complete = TRUE)
  )
})

test_that("a zsh session works where there's no bash, and ends with what it started", {
  dir <- local_elsewhere("zsh")
  bin <- file.path(dir, "elsewhere-bin")
  dir.create(bin)
  for (p in c("cat", "mkdir", "mkfifo", "od", "rm", "sleep", "zsh")) file.symlink(Sys.which(p), file.path(bin, p))
  # (what util-linux and busybox have)
  writeLines(c("#!/usr/bin/perl", "use POSIX; POSIX::setsid(); exec @ARGV;"), file.path(bin, "setsid"))
  Sys.chmod(file.path(bin, "setsid"), "755")
  withr::local_envvar(ELSEWHERE_PATH = bin)
  zsh_connect(ssh_to("zsh"))
  expect_equal(zsh_run("print ${commands[bash]-none}", intern = TRUE), "none")
  zsh_run("sleep 60 & pid=$!", intern = TRUE)
  pid <- zsh_get("pid")
  expect_true(running(pid))
  zsh_restart()
  expect_ended(pid)
  unlink(file.path(bin, "setsid"))
  expect_equal(zsh_run("print $((1 + 1))", intern = TRUE), "2")
})

test_that("variables go both ways, whatever is in them", {
  local_elsewhere()
  bash_connect(ssh_to())
  odd <- c("it's \"quoted\" $HOME `cmd` \\n %s", "", "two\nlines\n", "\t\u00e9\u2713")
  bash_set(a = odd, n = 3)
  expect_equal(bash_get("a"), odd)
  expect_equal(bash_get("n"), "3")
  expect_error(bash_get("never_set"), "is not set")
  # (more than a pipe holds at once)
  big <- strrep("0123456789abcd\u00e9\n", 20000)
  bash_set(big = big)
  expect_equal(bash_get("big"), big)
})

test_that("a document's chunks run there, without naming the place", {
  local_elsewhere(ELSEWHERE_BANNER = "Welcome")
  console <- capture.output(out <- knit_text(r"---(
```{r, include=FALSE}
bash_connect(c("ssh", "me@cluster.example.edu", "bash"), session = "far")
```

```{bash, session="far"}
echo one $ELSEWHERE
for i in 1 2; do
  echo "i=$i"
done
```

```{bash, session="far", colors=TRUE}
printf '\033[32mgreen\033[0m %s\n' "$i"
```

```{bash, error=TRUE, session="far"}
echo before; sleep 0.1
touch "$HOME/../drop"; sleep 60
echo never
```

```{bash, session="far"}
echo "${i-fresh} $ELSEWHERE"
```
)---"), type = "message")
  at <- function(s) regexpr(s, out, fixed = TRUE)
  expect_true(all(diff(c(at("echo one"), at("## one ssh"), at("done"), at("## i=1\n## i=2"))) > 0))
  expect_match(out, "## green 2", fixed = TRUE)
  expect_match(out, "## before", fixed = TRUE)
  expect_match(out, "## Error: the connection to the bash session was lost", fixed = TRUE)
  expect_match(out, "## fresh ssh", fixed = TRUE)
  expect_no_match(out, "## never|Welcome|example")
  expect_match(console, "me@cluster.example.edu", all = FALSE)
})

test_that("an R chunk that shows its errors doesn't name the place either", {
  local_elsewhere(ELSEWHERE_ASKS = "yes")
  place <- ssh_to()
  console <- capture.output(type = "message", {
    out <- knitr::knit(text = "```{r, error=TRUE}\nbash_connect(place)\n```", quiet = TRUE)
  })
  expect_match(out, "couldn't connect the bash session", fixed = TRUE)
  expect_no_match(out, "example")
  expect_match(console, "me@cluster.example.edu: Permission denied", all = FALSE)
})

test_that("a terminal on the other side is an error", {
  dir <- local_elsewhere()
  # (what remote.sh prints when it has one, and what a terminal makes of that)
  writeLines(c(
    "#!/bin/sh",
    "while read -r a b token rest; do",
    "  if [ \"$a\" = set ]; then printf '\\r\\n%s:end:1\\r\\n' \"$token\"; exit; fi",
    "done"
  ), file.path(dir, "bin", "docker"))
  res <- said(bash_connect(c("docker", "run", "-it", "img", "bash")))
  expect_match(res$message, "leave out the option that asks for one")
})

test_that("the end of a connection ends what ran there, and is an error", {
  dir <- local_elsewhere()
  bash_connect(ssh_to())
  # while a chunk runs
  bash_run("sleep 60 & pid=$!; sleep 61 & pid2=$!")
  pid <- bash_get("pid")
  bash_run(sprintf("(sleep 0.5; touch '%s/drop') &", dir))
  res <- said(bash_run("echo partial; sleep 62"))
  expect_match(res$message, "the connection to the bash session was lost, .*:\npartial")
  expect_no_match(res$message, "example")
  expect_match(res$console, "conch: ssh said:\n  Connection to me@cluster.example.edu closed")
  expect_ended(pid)
  expect_length(list.files(file.path(dir, "tmp")), 0)

  # between two chunks: not a new shell without a word
  expect_equal(bash_run("x=1; echo ${pid-fresh}", intern = TRUE), "fresh")
  file.create(file.path(dir, "drop"))
  Sys.sleep(0.5)
  expect_match(said(bash_run("echo ${x-unset}"))$message, "connection to the bash session was lost")
  expect_equal(bash_run("echo ${x-unset} $ELSEWHERE", intern = TRUE), "unset ssh")
  file.create(file.path(dir, "drop"))
  Sys.sleep(0.5)
  expect_match(said(bash_get("HOME"))$message, "connection to the bash session was lost")
})

test_that("a killed ssh, a timeout and a restart end what ran there", {
  dir <- local_elsewhere()
  bash_connect(ssh_to())
  start <- function() {
    bash_run("sleep 60 & pid=$!")
    bash_get("pid")
  }
  pid <- start()
  sessions$bash$default$signal(9)
  expect_ended(pid)
  expect_match(said(bash_run(":"))$message, "lost")

  pid <- start()
  time <- system.time(expect_error(bash_run("sleep 61", timeout = 1), "within 1 seconds"))
  expect_lt(time[["elapsed"]], 4)
  expect_ended(pid)
  expect_equal(bash_run("echo ${pid-fresh}", intern = TRUE), "fresh")

  # (also when the connection is full of output that nobody reads)
  pid <- start()
  send(sessions$bash$default, "yes")
  Sys.sleep(0.5)
  bash_restart()
  expect_ended(pid)
  expect_length(list.files(file.path(dir, "tmp")), 0)
})

test_that("a connection that can't be made is an error, and never a shell here", {
  local_elsewhere(ELSEWHERE_ASKS = "yes")
  res <- said(bash_connect(ssh_to()))
  expect_match(res$message, "couldn't connect the bash session \"default\": ssh ended with exit status 255")
  expect_no_match(res$message, "example")
  expect_match(res$message, "the console has what it said")
  expect_match(res$console, "Permission denied", fixed = TRUE)
  expect_match(said(bash_run("echo here"))$message, "couldn't connect")

  # a program that conch can't tell not to ask
  res <- said(bash_connect(c("kubectl", "exec", "-i", "pod", "--", "bash"), timeout = 1))
  expect_match(res$message, "no bash answered within 1 seconds")
  expect_match(res$console, "password:", fixed = TRUE)

  withr::local_envvar(ELSEWHERE_ASKS = NA)
  expect_match(said(bash_connect(c("docker", "run", "img", "bash")))$message, "its option -i is missing")
  expect_match(said(bash_connect(c("docker", "run", "-i", "img", "/no/bash")))$message, "exit status 127")
  expect_match(said(bash_connect(c("no_such_program_xyz", "h", "bash")))$message, "can't start no_such_program_xyz")
})

test_that("bash_connect() checks its command", {
  expect_error(bash_connect("ssh me@cluster bash"), "a string for each word")
  expect_error(bash_connect(c("ssh", "me@cluster")), "must end with the bash")
  expect_error(bash_connect(c("docker", "run", "-i", "bash:5")), "must end with the bash")
  expect_error(zsh_connect(ssh_to("bash")), "must end with the zsh")
  expect_error(bash_run(":", session = 1), "session")
  withr::local_options(conch.bash = c("ssh", "h", "bash"))
  expect_error(bash_run(":", session = "new"), "use bash_connect()", fixed = TRUE)
})

test_that("ssh never asks, and notices a dead connection", {
  options <- c("-o", "BatchMode=yes", "-o", "ServerAliveInterval=15")
  expect_equal(ssh_options(ssh_to()), c("ssh", options, "me@cluster.example.edu", "bash"))
  expect_equal(
    ssh_options(c("/usr/bin/ssh", "-oserveraliveinterval=60", "h", "bash")),
    c("/usr/bin/ssh", options[1:2], "-oserveraliveinterval=60", "h", "bash")
  )
  expect_equal(ssh_options(c("docker", "run", "img", "bash")), c("docker", "run", "img", "bash"))
})

test_that("output that comes between chunks isn't lost", {
  local_elsewhere()
  bash_connect(ssh_to())
  bash_run("set -v; (sleep 0.3; echo late) &", intern = TRUE)
  Sys.sleep(0.6)
  expect_equal(bash_run("echo next", intern = TRUE), c("late", "echo next", "next"))
})

test_that("a place without room for conch's files is an error", {
  dir <- local_elsewhere()
  bash_connect(ssh_to())
  bash_run("x=1")
  there <- list.files(file.path(dir, "tmp"), full.names = TRUE)
  Sys.chmod(there, "500")
  out <- bash_run("echo $x", intern = TRUE)
  expect_match(out, "conch can't write its files there", fixed = TRUE, all = FALSE)
  expect_equal(attr(out, "status"), 1L)
  Sys.chmod(there, "700")
  expect_equal(bash_run("echo $x", intern = TRUE), "1")
})

test_that("a slow connection works", {
  local_elsewhere(ELSEWHERE_DELAY = "0.1")
  bash_connect(ssh_to())
  expect_equal(bash_run(c("for i in 1 2; do", "echo $i", "done"), intern = TRUE), c("1", "2"))
})

test_that("R ends its connections as it exits", {
  skip_if_no_installed_conch()
  dir <- local_elsewhere()
  code <- sprintf(
    "conch:::bash_connect(c('ssh', 'h', 'bash')); conch::bash_run('sleep 60 & echo $! >%s/pid; sleep 0.1')", dir
  )
  processx::run(file.path(R.home("bin"), "Rscript"), c("-e", code), timeout = 30)
  expect_ended(readLines(file.path(dir, "pid")))
  expect_length(list.files(file.path(dir, "tmp")), 0)
})

test_that("a run there that's interrupted ends the session, and what it runs", {
  skip_if_no_installed_conch()
  dir <- local_elsewhere()
  file <- withr::local_tempfile(fileext = ".R", lines = c(
    "library(conch)",
    "bash_connect(c('ssh', 'h', 'bash'))",
    "x <- bash_run('a=1', intern = TRUE)",
    "cat('ready\\n')",
    sprintf("code <- 'echo old; sleep 60 & echo $! >%s/pid; wait; echo older'", dir),
    "tryCatch(bash_run(code), interrupt = function(e) cat('interrupted\\n'))",
    "bash_run('echo new ${a:-gone}; echo $HOME')"
  ))
  p <- processx::process$new(
    file.path(R.home("bin"), "Rscript"), file,
    stdout = "|", stderr = "2>&1", cleanup_tree = TRUE
  )
  withr::defer(p$kill_tree())
  for (i in 1:100) if (file.exists(file.path(dir, "pid"))) break else Sys.sleep(0.1)
  Sys.sleep(0.3)
  p$interrupt()
  p$wait(20000)
  out <- p$read_all_output()
  expect_match(out, "conch stopped the bash session")
  # (the new session is there too, not here)
  expect_match(out, paste0("interrupted\nnew gone\n", file.path(dir, "home"), "\n$"))
  expect_ended(readLines(file.path(dir, "pid")))
})

test_that("a session that got only half of a line is stopped", {
  stopped <- 0
  local_mocked_bindings(stop_process = function(p) stopped <<- stopped + 1)
  half <- function(end) list(is_alive = function() TRUE, write_input = end)
  tryCatch(
    send(half(function(x) signalCondition(structure(list(), class = c("interrupt", "condition")))), "a"),
    interrupt = function(e) NULL
  )
  expect_equal(stopped, 1)
  send(half(function(x) raw()), "a")
  expect_equal(stopped, 1)
})

test_that("a recording can't show a session that runs somewhere else", {
  local_elsewhere()
  bash_connect(ssh_to())
  expect_error(shell_start("bash", "default", tempdir()), "can't show the bash session \"default\"")
})
