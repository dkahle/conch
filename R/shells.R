# What differs between the shells conch runs. Everything else (sessions,
# marker protocol, splitting the output, the knitr engine) is shared.
# (Mathematica's kernel, Macaulay2 and Singular start the same way, but run code
# their own ways; see wolfram.R, macaulay2.R and singular.R. MATLAB and Lean start their own
# ways too; see matlab.R and lean.R. Node, Ruby, GAP and Sage run a driver; see driver.R.)

shell_path <- function(shell, path = NULL) {
  path <- path %||% getOption(paste0("conch.", shell))
  if (length(path) > 1 && shell %in% c("zsh", "bash")) {
    stop("a ", shell, " path is one string; to run a session somewhere else, use ", shell, "_connect()", call. = FALSE)
  }
  # An app bundle or install directory names the program inside it.
  find <- switch(shell,
    mathematica = wolfram_kernel, macaulay2 = m2_path, matlab = matlab_path, octave = octave_path,
    lean = lean_path, singular = singular_path, node = node_path, ruby = ruby_path,
    gap = gap_path, sage = sage_path
  )
  if (!is.null(find)) {
    if (is.null(path)) return(find())
    inside <- switch(shell,
      mathematica = kernel_in, macaulay2 = m2_in, matlab = matlab_in, octave = octave_in,
      lean = lean_in, singular = singular_in, node = node_in, ruby = ruby_in, gap = gap_in,
      sage = sage_in
    )(path)
    return(if (nzchar(inside)) inside else path)
  }
  if (shell == "fish") return(fish_path(path))
  if (is_windows()) return(switch(shell, zsh = windows_zsh(path), bash = windows_bash(path)))
  path %||% shell
}

# Skip startup files, so a document renders the same on any machine. The
# kernel's -noprompt also means no banner and no In/Out labels. M2 shouldn't
# stop in its debugger at an error, waiting for input. MATLAB can't skip its
# startup.m; -r sets the session up once that has run (see start_matlab()).
# Lean runs conch.lean, which runs the code (see start_lean()). Singular's help
# would open a web browser.
shell_args <- function(shell) {
  switch(shell,
    zsh = "-f",
    bash = c("--norc", "--noprofile"),
    fish = "--no-config",
    mathematica = c("-noinit", "-noprompt"),
    macaulay2 = c("-q", "--no-readline", "--silent", "--no-debug"),
    matlab = c(
      "-nodisplay", "-nosplash", "-r",
      paste(
        "try, addpath(getenv('CONCH_MATLAB')); conch_start;",
        "catch conch_error, fprintf('\\n%s:failed:%s\\n', getenv('CONCH_TOKEN'), conch_error.message); end"
      )
    ),
    octave = c("--no-gui", "--quiet", "--no-init-user", "--no-history"),
    lean = c("--run", system.file("lean", "conch.lean", package = "conch")),
    singular = c("-q", "--no-rc", "--browser=builtin"),
    node = node_args(),
    ruby = ruby_args(),
    gap = gap_args(),
    sage = sage_args()
  )
}

# A non-interactive bash runs the file named in BASH_ENV when it starts.
shell_env <- function(shell) {
  home <- if (is_windows()) windows_home()
  if (shell == "bash") return(c("current", BASH_ENV = "", home))
  if (shell == "octave") return(octave_env())
  if (shell == "node") return(node_env())
  if (shell == "ruby") return(ruby_env())
  if (shell == "gap") return(gap_env())
  if (shell == "sage") return(sage_env())
  if (shell == "zsh" && !is.null(home)) c("current", home)
}

# The first line a new session runs. It opens a private copy of stdout for
# conch's markers, so a chunk that runs `exec >file` can't swallow them and
# hang the render. bash sessions then run init.bash, and on Windows both shells
# run windows.sh; kernels load init.wl, and M2 init.m2. (fish has nothing to do:
# session.fish, which it starts with, does it all, and `exec` can't do that there.)
# `remote` is what remote.R knows about a session that runs somewhere else.
shell_init <- function(shell, session = "default", remote = NULL) {
  windows <- if (is.null(remote)) windows_init(shell, session)
  switch(shell,
    zsh = paste0("exec {__conch_fd}>&1; typeset -r __conch_fd", windows),
    bash = paste0(
      "exec 77>&1; \\builtin source ", sh_quote(conch_file("init.bash", remote)), " </dev/null",
      windows
    ),
    mathematica = sprintf("Get[%s];", wl_quote(system.file("init.wl", package = "conch"))),
    macaulay2 = sprintf(
      "load %s; setRandomSeed %s;",
      m2_quote(m2_sees(system.file("init.m2", package = "conch"), session)), the$m2_logs[[session]]$seed
    ),
    octave = "addpath(getenv('CONCH_OCTAVE')); conch_start;"
  )
}

# One of conch's own files, or the session's copy of it.
conch_file <- function(name, remote = NULL) {
  if (is.null(remote)) system.file(name, package = "conch") else file.path(remote$dir, name)
}

# Text as a word of the shell's code. In fish's single quotes, \\ and \' stand for
# \ and '.
quote_in <- function(shell, x) {
  if (shell != "fish") return(sh_quote(x))
  if (!length(x)) return(character())
  paste0("'", gsub("(['\\\\])", "\\\\\\1", x), "'")
}

# Where the session's private copy of stdout is.
marker_fd <- function(shell) switch(shell, zsh = "$__conch_fd", bash = "77")

windows_init <- function(shell, session) {
  if (!is_windows()) return("")
  paste0(
    "; \\builtin source ", sh_quote(system.file("windows.sh", package = "conch")), " ",
    sh_quote(the$groups[[shell]][[session]]$file), " </dev/null"
  )
}

# The line conch sends a session for each run: source the code (with stdin
# from /dev/null, so it can't read what conch sends next) and then print the
# end marker "\n<tok>:end:<status>\n". With `color`, color.sh sets the session
# up to ask programs for color before that, and puts it back after.
driver_line <- function(shell, file, tok, color = FALSE, remote = NULL) {
  if (shell == "fish") return(fish_driver_line(file, tok, color))
  line <- sprintf(
    "\\builtin source %s </dev/null; \\builtin printf '\\n%%s:end:%%d\\n' %s \"$?\" >&%s",
    sh_quote(file), tok, marker_fd(shell)
  )
  if (!color) return(line)
  ask <- sprintf(
    "{ \\builtin source %s %s; } </dev/null 2>/dev/null",
    sh_quote(conch_file("color.sh", remote)), c("on", "off")
  )
  paste(ask[1], line, ask[2], sep = "; ")
}

# A line that prints the marker "\n<tok>:<j>:<status>\n" after command j, on
# conch's private copy of stdout. It hands $? and $_ on to the next command
# unchanged; the `&&` keeps a failure from tripping `set -e`, and the
# redirect keeps the marker out of `set -x` traces. The last marker instead
# returns 0, so that `source` doesn't trip `set -e` when the last command
# failed in a way that wouldn't stop a script, as in `[[ -f x ]] && cat x`.
mark_line <- function(shell, tok, j, last = FALSE) {
  switch(shell,
    fish = sprintf("__conch_mark %s %d", tok, j),
    # (zsh still traces the `:` that puts $_ back; tidy_zsh() removes that.)
    zsh = {
      print <- sprintf("\\builtin printf '\\n%%s:%%d:%%d\\n' %s %d $1 >&$__conch_fd", tok, j)
      if (last) return(sprintf("() { %s } $? 2>/dev/null", print))
      sprintf('() { %s; \\return $1 } $? "$_" 2>/dev/null && \\builtin : "$_"', print)
    },
    # bash's markers also report $-, to tell tidy_bash() when xtrace was on.
    bash = {
      call <- sprintf('__conch_mark %s %d "$?"', tok, j)
      if (last) return(sprintf("{ %s || builtin :; } 2>/dev/null", call))
      sprintf('{ %s "$_" && builtin : "$_"; } 2>/dev/null', call)
    }
  )
}

# Take conch's own traces and echoes out of the output, and make messages
# name the shell, not conch's temp file.
tidy_output <- function(shell, x, file, tok, cmd, script) {
  if (shell == "fish") return(tidy_fish(x, file, tok))
  # `set -v` echoes conch's command line and marker lines as the shell reads them
  if (startsWith(x, paste0(cmd, "\n"))) x <- substring(x, nchar(cmd) + 2)
  for (m in unique(script$text[script$marker])) {
    x <- gsub(paste0(m, "\n"), "", x, fixed = TRUE)
  }
  switch(shell, zsh = tidy_zsh(x, file, tok, script), bash = tidy_bash(x, file, tok))
}

tidy_zsh <- function(x, file, tok, script) {
  # `set -x` traces conch's `source` and `printf`, and the markers' `:`
  x <- sub(paste0("^\\+[^\n]*> (builtin )?source [^\n]*", tok, "[^\n]*\n"), "", x)
  x <- sub(paste0("\\+[^\n >]*> (builtin )?printf [^\n]*", tok, "[^\n]*\n$"), "", x)
  marker_lines <- which(script$marker)
  if (length(marker_lines)) {
    x <- gsub(paste0(
      "\\+", rx_escape(file), ":(", paste(marker_lines, collapse = "|"), ")> [^\n]*\n"
    ), "", x)
  }
  # zsh names the temp file in messages and traces, "<file>:<line>", or
  # "<file>:<builtin>:<line>" for a builtin's error. Say "zsh", as `zsh -c`
  # does, with line numbers that don't count conch's marker lines.
  m <- gregexpr(paste0(rx_escape(file), ":([^:\\s]+:)?[0-9]+"), x, perl = TRUE)
  hits <- regmatches(x, m)[[1]]
  if (length(hits)) {
    at <- substring(hits, nchar(file) + 2)
    builtin <- sub("[0-9]+$", "", at)
    # (a syntax error found at the end of the file names the line after it)
    n <- pmin(as.integer(substring(at, nchar(builtin) + 1)), length(script$orig))
    regmatches(x, m) <- list(paste0("zsh:", builtin, script$orig[n]))
  }
  gsub(file, "zsh", x, fixed = TRUE)
}

# Also notes whether `set -x` was on when the code started and when it ended,
# from the traces of conch's own `source` and `printf`.
tidy_bash <- function(x, file, tok) {
  start <- paste0("^\\++ builtin source [^\n]*", tok, "[^\n]*\n")
  end <- paste0("\\++ builtin printf [^\n]*", tok, "[^\n]*\n$")
  xtrace <- c(grepl(start, x), grepl(end, x))
  x <- sub(end, "", sub(start, "", x))
  # bash names the file a command came from, "<file>: line <n>: ...". For a
  # function, that's the file of the chunk that defined it. Say "bash", as
  # `bash -c` does, with line numbers that don't count conch's marker lines.
  # (When the file running isn't the one being read, as for a syntax error in
  # an `eval` in such a function, bash names both: "<name>: <file>: line <n>".)
  # The name can only start where a word does: tried from every character, a
  # megabyte without a space would take minutes.
  rx <- paste0(
    "(?:(?<![^\\s:])[^\\s:]+: )?", rx_escape(dirname(file)), "/(conch[0-9a-f]+[.]sh): line ([0-9]+)"
  )
  m <- gregexpr(rx, x, perl = TRUE)
  hits <- regmatches(x, m)[[1]]
  if (length(hits)) {
    base <- sub(rx, "\\1", hits, perl = TRUE)
    n <- as.integer(sub(rx, "\\2", hits, perl = TRUE))
    for (i in seq_along(hits)) {
      orig <- the$line_maps[[base[i]]]
      # (a syntax error found at the end of the file names the line after it)
      if (length(orig)) n[i] <- orig[min(n[i], length(orig))]
    }
    regmatches(x, m) <- list(paste0("bash: line ", n))
  }
  x <- gsub(paste0(rx_escape(dirname(file)), "/conch[0-9a-f]+[.]sh"), "bash", x)
  structure(x, xtrace = xtrace)
}

# Code from a sourced file runs one level deeper than code from `bash -c`, so
# bash traces it as "++ cmd" where `bash -c` would show "+ cmd". Take the
# extra "+" off, in the output of commands that ran with xtrace on: on when
# they started or when they finished, going by the markers' $-.
untrace_level <- function(outputs, flags, done, xtrace) {
  n <- length(outputs)
  after <- grepl("x", flags)
  if (done < n) after[done + 1] <- xtrace[2]
  before <- c(xtrace[1], after[-n])
  for (k in which(before | after)) {
    outputs[k] <- gsub("(^|\n)\\+\\+", "\\1+", outputs[k])
  }
  outputs
}
