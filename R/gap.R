# GAP sessions. The driver in inst/gap/ runs the code; driver.R has what it shares with the
# other languages that work this way.

#' Run code in a persistent GAP session
#'
#' Sends GAP code to a long-lived GAP process, so the groups, functions and
#' variables it defines are still there for the next call, along with the
#' packages it loaded. This is what `gap` chunks use. GAP reads the code as if it
#' were typed at its prompt: each statement's value prints, unless the statement
#' ends with `;;`.
#'
#' An error stops the code there. GAP checks the code's syntax first, so with a
#' syntax error none of it runs.
#'
#' GAP breaks its lines at R's `width` option, unless the code sets a width of its
#' own with `SizeScreen()`.
#'
#' conch needs GAP 4.12 or later. GAP is found from `options(conch.gap = )` (the
#' GAP program, or the directory it's installed in), then `gap` on the `PATH`,
#' then where Homebrew, Linux and conda put it, then in a directory such as
#' `gap-4.16.1` in your home directory, `/opt` or `/usr/local`. It starts with
#' `-r`, so it skips your `gaprc` and `gap.ini`, and a document renders the same on
#' any machine. The packages in your own GAP directory are still there. conch can't
#' run GAP on Windows yet.
#'
#' @param code GAP code, as a string or a character vector of lines.
#' @inheritParams zsh_run
#' @return The exit status: 0, 1 if there was an error, or 2 if there was a syntax
#'   error, so nothing ran. With `intern = TRUE`, the output lines, with a
#'   `"status"` attribute when the status isn't 0.
#' @export
#' @examples
#' \dontrun{
#' gap_run("g := SymmetricGroup(4);;")
#' gap_run("Size(g); StructureDescription(DerivedSubgroup(g));")
#' gap_restart()
#' }
gap_run <- function(code, session = "default", intern = FALSE,
                    timeout = getOption("conch.timeout", Inf)) {
  finish_run(run_gap(as_lines(code), session, timeout), intern)
}

#' @rdname zsh_restart
#' @export
gap_restart <- function(session = "default") restart("gap", session)

#' The knitr engine for GAP chunks
#'
#' Loading conch makes this knitr's `gap` engine. Every `gap` chunk then runs
#' in one long-lived GAP process (see [gap_run()]), and each statement's value
#' appears right after its code, as at GAP's prompt. A statement that ends with
#' `;;` shows no value.
#'
#' These chunks take the options shell chunks do: `session`, `timeout`, `error`
#' and `engine.path` (see [eng_zsh()]).
#'
#' An error stops the chunk, and the render unless `error` is `TRUE`. Then the
#' error shows after the statement that failed, and the code after it shows
#' without output. With a syntax error, none of the chunk runs. Messages give
#' positions as `*stdin*:<line>`, counting lines from the top of the chunk.
#'
#' `quit;` and `QUIT;` end the session. The next chunk starts a fresh one.
#'
#' @inheritParams eng_zsh
#' @return The chunk's output, for knitr.
#' @export
eng_gap <- function(options) eng_shell(options, "gap")

cache_gap <- function(options) cache_shell(options, "gap")

# Where to find GAP when neither engine.path nor options(conch.gap) says. (An R started from the
# Dock or the Finder has a short PATH. GAP itself has no installer for the Mac or Linux: people
# build it in a folder of their own, or get it from Homebrew, conda or their system.)
gap_path <- function() {
  built <- Sys.glob(c("~/gap-4*", "/opt/gap-4*", "/usr/local/gap-4*"))
  newest <- order(numeric_version(sub(".*/gap-", "", built), strict = FALSE), decreasing = TRUE)
  conda <- c("miniforge3", "mambaforge", "miniconda3", "anaconda3")
  candidates <- c(
    unname(Sys.which("gap")), "/opt/homebrew/bin/gap", "/usr/local/bin/gap",
    "/home/linuxbrew/.linuxbrew/bin/gap", "/usr/bin/gap",
    built[newest], file.path("~", conda), file.path("/opt", conda)
  )
  found <- Filter(nzchar, vapply(candidates, gap_in, "", USE.NAMES = FALSE))
  if (!length(found)) {
    stop(
      "can't find GAP; install it (see https://www.gap-system.org), or set ",
      "`options(conch.gap = )` to its path",
      call. = FALSE
    )
  }
  found[1]
}

# The GAP a path names: the path itself, or the program in a folder that GAP was built in or
# installed in. "" if there's none.
gap_in <- function(path) {
  if (is_windows()) stop("conch can't run GAP on Windows yet", call. = FALSE)
  path <- path.expand(path)
  if (!nzchar(path) || !file.exists(path)) return("")
  if (!dir.exists(path)) return(path)
  inside <- file.path(path, c("gap", "bin/gap"))
  inside <- inside[file.exists(inside) & !dir.exists(inside)]
  if (length(inside)) inside[1] else ""
}

# No banner (-b), no prompts (-q), no line editing (-n), no break loop at an error (-T), and
# none of the user's own settings (-r).
gap_args <- function() c("-q", "-b", "-n", "-T", "-r", driver_file("gap", "conch.g"))

# GAP reads the driver's lines from file descriptor 3, so that stdin can be empty for the code
# and for the programs it starts. conch's end of stdin can be a socket, which GAP can't open by
# a name in /dev/fd on Linux, so the lines go through a named pipe. (GAP takes the place of the
# shell, so its exit status is what conch gets.)
gap_command <- function(command) {
  script <- paste(
    "exec 3<&0; mkfifo \"$1\" || exit; cat <&3 >\"$1\" 2>/dev/null &",
    "exec 3<\"$1\"; rm -f \"$1\"; shift; exec \"$@\" </dev/null"
  )
  c("/bin/sh", "-c", script, "sh", temp_path("conch-gap"), command)
}

# The environment of a new session, as processx takes it.
gap_env <- function() NULL

run_gap <- function(lines, session = "default", timeout = Inf, path = NULL, hold = FALSE) {
  # (the widths that GAP takes)
  width <- min(max(getOption("width"), 20), 4096)
  run_driver("gap", lines, session, timeout, path, hold, fields = width, tidy = gap_tidy)
}

# Without what GAP says as it starts, and with GAP's own name for code that's typed at its
# prompt. (It calls what the driver gives it "stream".)
gap_tidy <- function(outputs, file) {
  outputs[1] <- sub("^.*\n\001ready\n", "", outputs[1])
  # (the titles and texts of its help have colors in them)
  outputs <- gsub("\033\\[[0-9;]*m", "", outputs)
  gsub("( in| at|@) stream:(?=[0-9]+)", "\\1 *stdin*:", outputs, perl = TRUE)
}
