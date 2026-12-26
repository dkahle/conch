# Sessions that run somewhere else: on another computer, over ssh, or in a
# container. The user gives a command that starts a bash (or zsh) there, and
# conch talks to it through its stdin and stdout, so nothing else has to be
# there, and nothing here has to be reachable from there. What a session on
# this computer reads from files, the session gets as text, and writes to files
# of its own (see upload()); what it leaves in files for R comes back as text
# too (see download()). Everything in between is the same code.

#' Run a shell session somewhere else
#'
#' Connects a `bash` or `zsh` session to another computer or a container, so
#' the chunks that use the session run there. All else about them stays the
#' same: what one chunk sets up is there for the next, each command's output
#' follows its code, and R can read and set the shell's variables.
#'
#' `command` is what you would type in a terminal to start a bash there, one
#' word to a string, without an option that asks for a terminal (`-t`):
#'
#' * `c("ssh", "me@cluster", "bash")`
#' * `c("docker", "run", "-i", "--rm", "debian", "bash")`, for a new container
#'   that's gone when the session ends. `-i` has to be there.
#' * `c("docker", "exec", "-i", "my-container", "bash")`, for one that runs.
#'
#' Other programs that start a bash somewhere and pass its input and output
#' along, such as `podman`, `kubectl` or `singularity`, should do as well, but
#' haven't been tried.
#'
#' There, conch needs only bash or zsh, a folder for temporary files, and the
#' programs that every Linux and macOS has (such as `cat` and `od`). `docker
#' run` downloads an image that isn't there yet, which can take longer than
#' `timeout`, so pull a big one first.
#'
#' Call it in a hidden setup chunk (`include: false`), which keeps the names of
#' hosts and images out of the document. conch leaves them out of its errors
#' too: what `ssh` or `docker` itself says about a problem goes to the console.
#' If the session is running already, it starts over.
#'
#' The session starts in the folder that the command starts in, such as your
#' home folder there, with that place's environment variables. It doesn't see
#' the document's folder, unless you see to that, as with docker's `-v`.
#'
#' @section Passwords:
#' conch can't pass on a question. For `ssh`, it turns on `BatchMode`, so that a
#' connection that needs a password, or has a host key that's new, fails right
#' away. Connect once in a terminal to accept the host key, and use a key, with
#' `ssh-agent` if it has a passphrase. Where it takes a password or a code every
#' time, set up `ControlMaster` and `ControlPath` in your `~/.ssh/config` and
#' keep a connection open in a terminal, which conch's then goes through.
#'
#' @section When the connection ends:
#' If it's lost, the chunk that was running, or else the next one, stops the
#' render with an error, as after a timeout. For `ssh`, conch turns on
#' `ServerAliveInterval`, to find out within a minute. With `error: true` the
#' render goes on, and the chunk after that connects again, to a new shell. A
#' session never falls back to this computer.
#'
#' As soon as the other side notices that the connection is gone, it ends the
#' session and what it runs, and deletes conch's files. What a chunk detached on
#' purpose, such as a job for a cluster's queue or a program started with
#' `setsid`, goes on. If this computer drops off the network without a word, it
#' depends on the server's settings when it notices.
#'
#' @param command The command that starts the shell there, as a character
#'   vector: the program, then its arguments, the last of which is `bash` or
#'   `zsh`, or the path of one. `NULL` brings the session back to this computer.
#' @param timeout Seconds to wait for the shell to answer.
#' @inheritParams zsh_run
#' @return `NULL`, invisibly.
#' @export
#' @examples
#' \dontrun{
#' bash_connect(c("docker", "run", "-i", "--rm", "debian", "bash"))
#' bash_run("cat /etc/os-release")
#' bash_connect(c("ssh", "me@cluster", "bash"), session = "cluster")
#' bash_run("hostname", session = "cluster")
#' }
bash_connect <- function(command, session = "default", timeout = 60) {
  connect("bash", command, session, timeout)
}

#' @rdname bash_connect
#' @export
zsh_connect <- function(command, session = "default", timeout = 60) {
  connect("zsh", command, session, timeout)
}

connect <- function(shell, command, session, timeout) {
  check_session(session)
  if (!is.null(command)) check_command(command, shell)
  forget_session(shell, session)
  the$remotes[[remote_key(shell, session)]] <- NULL
  if (is.null(command)) return(invisible())
  # Note it before trying, so that nothing meant to run there runs here.
  remote <- new.env(parent = emptyenv())
  remote$shell <- shell
  remote$session <- session
  remote$command <- ssh_options(command)
  remote$timeout <- timeout
  # At the end of R, too, close the connection properly.
  reg.finalizer(remote, close_remote, onexit = TRUE)
  the$remotes[[remote_key(shell, session)]] <- remote
  start_remote(remote)
  invisible()
}

# (These errors leave out the command, which names hosts and users.)
check_command <- function(command, shell) {
  if (!is.character(command) || length(command) < 2 || anyNA(command)) {
    stop(sprintf(paste(
      "`command` must be a character vector with a string for each word,",
      "as in c(\"ssh\", \"me@cluster\", \"%s\")"
    ), shell), call. = FALSE)
  }
  if (!grepl(sprintf("^%s[0-9.-]*([.]exe)?$", shell), basename(command[length(command)]))) {
    stop(sprintf(paste(
      "`command` must end with the %1$s to start there, `%1$s` or its path,",
      "as in c(\"ssh\", \"me@cluster\", \"%1$s\")"
    ), shell), call. = FALSE)
  }
}

# ssh asks for a password or about a host key in a place where nobody would see
# it, unless BatchMode is on, and by itself waits for hours for a computer
# that's gone.
ssh_options <- function(command) {
  if (!grepl("^ssh([.]exe)?$", basename(command[1]))) return(command)
  options <- c("BatchMode=yes", "ServerAliveInterval=15")
  given <- vapply(sub("=.*", "", options), function(o) any(grepl(o, command, ignore.case = TRUE)), NA)
  append(command, rbind(rep("-o", sum(!given)), options[!given]), after = 1)
}

remote_key <- function(shell, session) paste(shell, session)

# What conch knows about the session's connection; NULL for one that runs here.
get_remote <- function(shell, session) the$remotes[[remote_key(shell, session)]]

start_remote <- function(remote) {
  shell <- remote$shell
  remote$token <- basename(tempfile("conch"))
  remote$early <- ""
  remote$dir <- NULL
  remote$ended <- NULL
  # What ssh or docker itself says: it can name the host, so it doesn't belong
  # with the output. (A file, which conch doesn't have to keep reading.)
  remote$errors <- tempfile("conch-errors")
  args <- shell_args(shell)
  p <- tryCatch(
    processx::process$new(
      remote$command[1], c(remote$command[-1], args),
      stdin = "|", stdout = "|", stderr = remote$errors,
      wd = getwd(), cleanup = TRUE, cleanup_tree = TRUE
    ),
    error = function(e) stop("can't start ", basename(remote$command[1]), call. = FALSE)
  )
  remote$process <- p
  assign(remote$session, p, envir = sessions[[shell]])
  connected <- FALSE
  on.exit(if (!connected) forget_session(shell, remote$session), add = TRUE)

  word <- remote$command[length(remote$command)]
  send(p, c(
    "if [ -n \"$ZSH_VERSION\" ] && command -v bash >/dev/null; then exec bash --norc --noprofile; fi",
    paste("set --", remote$token, paste(sh_quote(c(word, args)), collapse = " ")),
    readLines(system.file("remote.sh", package = "conch"))
  ), remote$timeout)
  # (whatever comes before the answer, such as a login message, isn't output)
  res <- read_result(p, remote$token, remote$timeout, remote)
  if (res$state != "done" || res$status != 0) connect_failure(res, remote)
  dir <- paste0("(?s).*\n", remote$token, ":dir:([^\n]*)\n.*")
  remote$dir <- sub(dir, "\\1", paste0(res$output, "\n"), perl = TRUE)

  files <- c("init.bash", "split.bash", "color.sh")
  uploads <- vapply(files, function(name) {
    text <- readLines(system.file(name, package = "conch"), encoding = "UTF-8")
    upload(text, file.path(remote$dir, name))
  }, "")
  send(p, c(uploads, shell_init(shell, remote = remote)), remote$timeout)
  there <- paste(sprintf("[[ -s %s ]]", sh_quote(file.path(remote$dir, files))), collapse = " && ")
  res <- ask(remote, there, remote$timeout)
  if (res$state == "done" && res$status != 0) res$status <- 2L
  if (res$state != "done" || res$status != 0) connect_failure(res, remote)
  connected <- TRUE
  p
}

connect_failure <- function(res, remote) {
  shell <- remote$shell
  shown <- show_errors(remote, res$output)
  why <- switch(res$state,
    timeout = sprintf("no %s answered within %s seconds", shell, format(remote$timeout)),
    done = switch(res$status,
      "it got a terminal there; leave out the option that asks for one (-t, -tt or -it)",
      "conch can't write temporary files there; set TMPDIR there to a folder with room"
    ),
    paste0(
      basename(remote$command[1]), " ended",
      if (is.numeric(res$status)) paste(" with exit status", res$status),
      " before a ", shell, " answered"
    )
  )
  stop(
    "couldn't connect the ", shell, " session \"", remote$session, "\": ", why,
    if (shown) "; the console has what it said",
    if (res$state != "done") {
      needs_i <- grepl("^(docker|podman|kubectl)", basename(remote$command[1])) &&
        !any(grepl("^(-[a-zA-Z]*i|--(interactive|stdin))", remote$command))
      if (needs_i) " (its option -i is missing)" else paste0(" (?", shell, "_connect has advice)")
    },
    call. = FALSE
  )
}

# Print what the connection's program said, to the console only: these texts
# name hosts and users, and an R chunk's messages and errors can end up in the
# document. TRUE if there was something to print.
show_errors <- function(remote, output = "") {
  said <- if (file.exists(remote$errors)) readLines(remote$errors, warn = FALSE)
  said <- c(split_lines(sub("^\n+", "", output)), said)
  if (length(said)) {
    cat(c(paste0("conch: ", basename(remote$command[1]), " said:"), paste0("  ", said)),
      file = stderr(), sep = "\n")
  }
  length(said) > 0
}

# Hang up, and give the other side a moment to end the session: a program that
# is killed, such as docker, can't always see to that.
close_remote <- function(remote) {
  p <- remote$process
  if (is.null(p) || !p$is_alive()) return(invisible())
  try(close(p$get_input_connection()), silent = TRUE)
  if (is.null(remote$dir)) return(invisible()) # (nothing runs there yet)
  end <- Sys.time() + 5
  while (p$is_alive() && Sys.time() < end) {
    # (it may be waiting for conch to read)
    p$poll_io(100)
    try(p$read_output(), silent = TRUE)
  }
  invisible()
}

# Write lines to a session, to the end: a pipe takes only so much at a time.
send <- function(p, lines, timeout = Inf) {
  # (Interrupted, it would leave half a line there for the next run to add to.)
  sent <- FALSE
  on.exit(if (!sent) stop_process(p))
  start <- Sys.time()
  left <- charToRaw(paste0(lines, "\n", collapse = ""))
  while (length(left) && p$is_alive() && difftime(Sys.time(), start, units = "secs") < timeout) {
    # (an error means that it's gone, which read_result() sees too)
    left <- tryCatch(p$write_input(left), error = function(e) raw())
    if (length(left)) Sys.sleep(0.005)
  }
  sent <- TRUE
}

# A command that writes text to a file there. The shell's own printf does it, so
# no program is needed, in plain ASCII, which gets through whatever the locale.
upload <- function(lines, file) {
  file <- sh_quote(file)
  text <- escape_text(paste0(enc2utf8(lines), "\n", collapse = ""))
  sprintf(paste(
    "{ \\builtin printf %%b '%1$s' >|%2$s; } 2>/dev/null ||",
    "{ \\command rm -f %2$s; \\builtin echo \"conch can't write its files there\"; } >&2"
  ), text, file)
}

# (`%b` takes a byte as \0 and three octal digits)
escape_text <- function(text) {
  codes <- sprintf("\\0%03o", 0:255)
  plain <- setdiff(32:126, utf8ToInt("'\\"))
  codes[plain + 1] <- strsplit(intToUtf8(plain), "")[[1]]
  codes[utf8ToInt("\\") + 1] <- "\\\\"
  codes[utf8ToInt("\n") + 1] <- "\\n"
  paste(codes[as.integer(charToRaw(text)) + 1], collapse = "")
}

# The contents of a file there, or nothing if there's no such file; and delete
# it. (od is on every system; base64 isn't.)
download <- function(remote, file, timeout = Inf) {
  file <- sh_quote(file)
  res <- ask(remote, sprintf(
    "[[ ! -e %1$s ]] || { \\command od -An -v -tx1 %1$s && \\command rm -f %1$s; }", file
  ), timeout)
  if (res$state != "done" || res$status != 0) {
    stop("couldn't read a file of the ", remote$shell, " session", call. = FALSE)
  }
  hex <- strsplit(res$output, "[ \n]+")[[1]]
  as.raw(strtoi(hex[nzchar(hex)], 16L))
}

# Run a command of conch's own in the session, between chunks. What the
# session's background jobs printed since the last chunk comes along with the
# answer; keep that for the next chunk.
ask <- function(remote, command, timeout) {
  tok <- basename(tempfile("conch"))
  line <- sprintf(paste(
    "{ \\builtin printf '\\n%%s:says\\n' %1$s;",
    "{ %2$s; } && \\builtin printf '\\n%%s:end:0\\n' %1$s || \\builtin printf '\\n%%s:end:1\\n' %1$s;",
    "} </dev/null >&%3$s 2>/dev/null"
  ), tok, command, marker_fd(remote$shell))
  send(remote$process, line, timeout)
  res <- read_result(remote$process, tok, timeout, remote)
  says <- paste0("\n", tok, ":says\n")
  at <- regexpr(says, res$output, fixed = TRUE)
  if (at > 0) {
    # (`set -v` echoes the line)
    early <- sub(paste0(line, "\n"), "", substr(res$output, 1, at - 1), fixed = TRUE)
    remote$early <- paste0(remote$early, early)
    res$output <- substring(res$output, at + nchar(says))
  }
  res
}

# command_starts(), by the parser of the shell that will run the code: the one
# on this computer may be older, or not there at all. If it finds that the
# session is gone, it leaves that to run_code() to say.
remote_starts <- function(lines, remote, timeout) {
  get_session(remote$shell, remote$session)
  file <- file.path(remote$dir, basename(tempfile("conch-split")))
  # (with an empty environment, so nothing that a chunk exported gets in the way)
  parse <- switch(remote$shell,
    bash = sprintf(
      "\\builtin exec -c \"$BASH\" --norc --noprofile %s %s",
      sh_quote(file.path(remote$dir, "split.bash")), sh_quote(file)
    ),
    zsh = sprintf(
      "exec -c %s %s <%s 2>&1 >/dev/null",
      sh_quote(remote$command[length(remote$command)]), paste(zsh_parse_args, collapse = " "), sh_quote(file)
    )
  )
  command <- sprintf("%s; ( %s ); \\command rm -f %s", upload(lines, file), parse, sh_quote(file))
  res <- ask(remote, command, timeout)
  if (res$state != "done") {
    remote$ended <- list(state = res$state, status = res$status, output = "")
    return()
  }
  switch(remote$shell, bash = read_bash_starts(res$output), zsh = read_zsh_starts(res$output, length(lines)))
}
