# What's different about fish. Its syntax isn't sh's, it has no `exec 77>&1`, and
# it reads all of its standard input before it runs any of it. So a session
# runs inst/session.fish, a loop that reads a line from conch and runs it, and
# conch's lines for it are the ones here. All else is as for zsh and bash (see
# shells.R).

# (RStudio, started from the Dock, may not have Homebrew's folder on its PATH.)
fish_path <- function(path = NULL) {
  if (is_windows()) stop("conch can't run fish on Windows yet", call. = FALSE)
  if (!is.null(path)) return(path)
  candidates <- c(
    Sys.which("fish"),
    "/opt/homebrew/bin/fish", "/usr/local/bin/fish", "/home/linuxbrew/.linuxbrew/bin/fish", "/usr/bin/fish"
  )
  found <- candidates[file.exists(candidates)]
  if (!length(found)) {
    stop(
      "can't find fish; install it (see https://fishshell.com), or set `options(conch.fish = )` to its path",
      call. = FALSE
    )
  }
  unname(found[1])
}

# As driver_line(). (A chunk can't point fish's own stdout somewhere else, so the
# markers need no copy of it.)
fish_driver_line <- function(file, tok, color = FALSE) {
  line <- sprintf(
    "builtin source %s </dev/null; builtin printf '\\n%%s:end:%%s\\n' %s $status",
    quote_in("fish", file), tok
  )
  if (!color) return(line)
  script <- quote_in("fish", system.file("color.fish", package = "conch"))
  ask <- sprintf("builtin source %s %s </dev/null 2>/dev/null", script, c("on", "off"))
  paste(ask[1], line, ask[2], sep = "; ")
}

# Where top-level commands start; see split.fish. fish checks the syntax of a
# file before it runs any of it, so code with an error in it, or without its
# end, is one piece that does nothing but fail. Neither runs the code.
fish_starts <- function(file, path) {
  run <- function(...) {
    processx::run(
      shell_path("fish", path), c(shell_args("fish"), ...),
      error_on_status = FALSE, timeout = 60
    )
  }
  tryCatch(
    {
      if (run("-n", file)$status != 0) return(list(starts = 1L, complete = FALSE))
      starts <- as.integer(split_lines(run(system.file("split.fish", package = "conch"), file)$stdout))
      if (identical(starts[1], 1L) && !anyNA(starts)) list(starts = starts, complete = TRUE)
    },
    error = function(e) NULL
  )
}

# fish says where an error happened in lines such as
#
#   /tmp/conch1a2b.fish (line 3): ...
#   in function 'f' with arguments 'x'
#   	called on line 7 of file /tmp/conch1a2b.fish
#   from sourcing file /tmp/conch1a2b.fish
#   	called on line 1 of file .../session.fish
#
# Say "fish" for conch's file, as `fish -c` does, with line numbers that don't
# count conch's marker lines, and leave out where conch's own files come in.
tidy_fish <- function(x, file, tok) {
  if (!nzchar(x)) return(x)
  x <- untrace_fish(x, tok)
  # (it writes the home folder as ~)
  home <- sub("/$", "", Sys.getenv("HOME"))
  dir <- dirname(file)
  short <- if (nzchar(home) && startsWith(dir, home)) paste0("~", substring(dir, nchar(home) + 1)) else dir
  ours <- paste0("(?:", rx_escape(dir), "|", rx_escape(short), ")/(conch[0-9a-f]+[.]fish)")
  if (!grepl(ours, x, perl = TRUE)) return(x)
  loop <- "/(?:conch|inst)/session[.]fish"
  x <- gsub(paste0("(?m)^[^\n]*", ours, "\n\t[^\n]*", loop, "\n"), "", x, perl = TRUE)
  # (a syntax error, which it has explained by then)
  x <- gsub(paste0("(?m)^source: [^\n]*", ours, "[^\n]*\n"), "", x, perl = TRUE)
  x <- fish_lines(x, paste0(ours, " \\(([^ ()\n]+) ([0-9]+)\\)"), 1, 3, "fish (\\2 %d)")
  x <- fish_lines(x, paste0("line ([0-9]+) of file ", ours), 2, 1, "line %d")
  gsub(ours, "fish", x, perl = TRUE)
}

# Replace what `rx` matches with `new`, in which %d is the code's own line number.
# `base` and `n` are the groups with the file's name and its line.
fish_lines <- function(x, rx, base, n, new) {
  m <- gregexpr(rx, x, perl = TRUE)
  hits <- regmatches(x, m)[[1]]
  if (!length(hits)) return(x)
  group <- function(k) sub(rx, paste0("\\", k), hits, perl = TRUE)
  lines <- mapply(group(base), as.integer(group(n)), FUN = function(b, i) {
    orig <- the$line_maps[[b]]
    if (length(orig)) orig[min(i, length(orig))] else i
  })
  text <- mapply(function(hit, line) sub(rx, sprintf(new, as.integer(line)), hit, perl = TRUE), hits, lines)
  regmatches(x, m) <- list(unname(text))
  x
}

# With fish_trace on, fish says what it runs, with a dash more for each level it's
# in: "---> echo hi". Take out conch's own commands, and the four dashes that a
# chunk's code has more than a script's.
untrace_fish <- function(x, tok) {
  own <- paste0(
    "(?m)^-*> (?:(?:builtin )?(?:source|printf|eval|__conch_mark) [^\n]*", tok, "[^\n]*",
    "(?:\n-*> set -l __conch_s [0-9]+)?|__conch_next)(?:\n-*> set -l fish_trace)?\n"
  )
  if (!grepl(own, x, perl = TRUE)) return(x)
  # (The loop's own two lines come after the end of the chunk before. R may have
  # stopped reading between them, and then this output starts with the second.)
  x <- sub("\\A-*> set -l fish_trace\n", "", x, perl = TRUE)
  gsub("(?m)^----(-*> )", "\\1", gsub(own, "", x, perl = TRUE), perl = TRUE)
}

# (In fish, `exit` only ends the chunk.)
fish_ended <- function(res) {
  sprintf(paste(
    "the fish session ended with exit status %d (an `exec`, or a crash), so its",
    "variables and other state are gone"
  ), res$status)
}

#' Color fish code
#'
#' Pandoc, which colors the code in R Markdown and Quarto documents, has no
#' grammar for fish. conch comes with one, in the KDE format pandoc reads, and
#' this gives its path. It colors `fish` code blocks, in HTML and PDF.
#'
#' In R Markdown, pass it to pandoc in the output format's options:
#'
#' ```yaml
#' output:
#'   html_document:
#'     pandoc_args: !expr c("--syntax-definition", conch::fish_syntax())
#' ```
#'
#' Quarto's options can't run R, so copy the file next to the document once, with
#' `file.copy(conch::fish_syntax(), ".")`, and name it there:
#'
#' ```yaml
#' syntax-definitions:
#'   - fish.xml
#' ```
#'
#' @return The path of the grammar, a file named `fish.xml`.
#' @export
#' @examples
#' fish_syntax()
fish_syntax <- function() system.file("syntax", "fish.xml", package = "conch")
