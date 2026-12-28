# Singular sessions. Singular isn't a shell either, so, as for the Wolfram kernel
# and Macaulay2, these stand in for the shell pieces in shells.R, run.R and
# split.R. For each run conch writes the code to a file, and has Singular read
# that with `<`, as if it were typed at its prompt. With `echo` on, Singular marks
# each line as it reads it, "<file>   <line>> <the line>", so what it prints
# after a mark is that line's output. Nothing of conch's stays in the session.
# Sessions, timeouts and read_result() are shared with the shells.

#' Run code in a persistent Singular session
#'
#' Sends Singular code to a long-lived Singular process, so the rings, ideals and
#' procedures it defines are still there for the next call, along with the
#' current ring and the libraries it loaded. This is what `singular` chunks use.
#' Singular reads the code as if it were typed at its prompt, and its results
#' print just as Singular prints them.
#'
#' An error stops the code there, except in a place where Singular itself goes
#' on: an error in an `if`, `for` or `while` block, in `execute()` or in a file
#' that the code reads with `<` ends only that. The status is 1 all the same.
#'
#' Singular is found from `options(conch.singular = )` (the Singular program, or
#' the directory it's installed in), then `Singular` on the `PATH`, then where
#' Homebrew and Linux put it. It starts with `--no-rc`, so it skips your
#' `.singularrc`, and a document renders the same on any machine.
#'
#' @param code Singular code, as a string or a character vector of lines.
#' @inheritParams zsh_run
#' @return The exit status: 0, or 1 if there was an error. With `intern = TRUE`,
#'   the output lines, with a `"status"` attribute when the status isn't 0.
#' @export
#' @examples
#' \dontrun{
#' singular_run("ring r = 0, (x, y), dp;")
#' singular_run("ideal i = x2 - y, xy - 1; std(i);")
#' singular_restart()
#' }
singular_run <- function(code, session = "default", intern = FALSE,
                         timeout = getOption("conch.timeout", Inf)) {
  finish_run(run_singular(as_lines(code), session, timeout), intern)
}

#' @rdname zsh_restart
#' @order 7
#' @export
singular_restart <- function(session = "default") restart("singular", session)

#' The knitr engine for Singular chunks
#'
#' Loading conch makes this knitr's `singular` engine. Every `singular` chunk
#' then runs in one long-lived Singular process (see [singular_run()]), and each
#' statement's output appears right after its code, as Singular prints it.
#'
#' These chunks take the options shell chunks do: `session`, `timeout`, `error`
#' and `engine.path` (see [eng_zsh()]).
#'
#' Output follows the chunk's `comment` option in Singular's terms: with a prefix
#' set (knitr's `##`, or `#>`), output lines start with `//` instead, so the code
#' and its output read as valid Singular. With `comment: ""` (Quarto's default),
#' output appears as it is.
#'
#' An error stops the chunk, and the render unless `error` is `TRUE`. Then the
#' error shows after the statement that failed, and the code after it shows
#' without output. (An error in an `if`, `for` or `while` block or in `execute()`
#' stops the render too, but with `error: true` the statements after it run, as
#' they do at Singular's prompt.) Messages give positions as `STDIN line <line>`,
#' counting lines from the top of the chunk. In a procedure, Singular counts them
#' its own way, from the procedure's start.
#'
#' conch uses Singular's `echo` and `monitor()` itself, so what a chunk does with
#' them lasts only until its end.
#'
#' @inheritParams eng_zsh
#' @return The chunk's output, for knitr.
#' @export
eng_singular <- function(options) eng_shell(options, "singular")

#' Color Singular code
#'
#' Pandoc, which colors the code in R Markdown and Quarto documents, has no
#' grammar for Singular. conch comes with one, in the KDE format pandoc reads, and
#' this gives its path. It colors `singular` code blocks, in HTML and PDF, with
#' Singular's own lists of its keywords, types, functions and system variables,
#' and the output conch puts in them reads as comments.
#'
#' In R Markdown, pass it to pandoc in the output format's options:
#'
#' ```yaml
#' output:
#'   html_document:
#'     pandoc_args: !expr c("--syntax-definition", conch::singular_syntax())
#' ```
#'
#' Quarto's options can't run R, so copy the file next to the document once, with
#' `file.copy(conch::singular_syntax(), ".")`, and name it there:
#'
#' ```yaml
#' syntax-definitions:
#'   - singular.xml
#' ```
#'
#' @return The path of the grammar, a file named `singular.xml`.
#' @export
#' @examples
#' singular_syntax()
singular_syntax <- function() system.file("syntax", "singular.xml", package = "conch")

cache_singular <- function(options) cache_shell(options, "singular")

# Where to find Singular when neither engine.path nor options(conch.singular)
# says. (An R started from the Dock or the Finder doesn't have Homebrew's bin on
# its PATH.)
singular_path <- function() {
  candidates <- c(
    unname(Sys.which("Singular")),
    "/opt/homebrew/bin/Singular", "/usr/local/bin/Singular", "/usr/bin/Singular"
  )
  found <- Filter(nzchar, vapply(candidates, singular_in, "", USE.NAMES = FALSE))
  if (!length(found)) {
    stop(
      "can't find Singular; set `options(conch.singular = )` to the path of Singular",
      call. = FALSE
    )
  }
  found[1]
}

# The Singular a path names: the path itself, or bin/Singular in an install
# directory. "" if there's none.
singular_in <- function(path) {
  path <- path.expand(path)
  if (!nzchar(path) || !file.exists(path)) return("")
  if (!dir.exists(path)) return(path)
  inside <- file.path(path, "bin", "Singular")
  if (file.exists(inside) && !dir.exists(inside)) inside else ""
}

# Run `lines` in a session. Each statement's output comes back separately, in
# `units`. With `hold`, the output comes back as one piece.
run_singular <- function(lines, session = "default", timeout = Inf, path = NULL, hold = FALSE) {
  p <- get_session("singular", session, path)
  # The file's random name doubles as the token in the markers, as for shells.
  file <- temp_path("conch", fileext = ".sing")
  tok <- sub("[.]sing$", "", basename(file))
  outer <- paste0(file, ".run")
  printed <- paste0(file, ".out")
  on.exit(unlink(c(file, outer, printed)), add = TRUE)

  code <- singular_split(lines)
  runs <- if (is.null(code$problem)) lines else lines[seq_len(code$starts[code$at] - 1L)]
  # The last line only runs if Singular gets that far, and is in no statement by
  # then: `type` can't go on with one. (A backslash would join it to the code.)
  sent <- c(
    runs, if (length(runs) && endsWith(runs[length(runs)], "\\")) "",
    sprintf('type "%s:done";', tok)
  )
  write_code(sent, file)
  # An error makes Singular leave the file that it's in, so the end marker is in
  # another one, which reads the code's. What Singular prints goes to the
  # monitor's file too, but its errors don't.
  write_code(c(
    sprintf('monitor(%s, "o"); echo = 1;', m2_quote(printed)),
    sprintf("< %s;", m2_quote(file)),
    'echo = 0; monitor("");',
    sprintf('newline + "%s:end:0";', tok)
  ), outer)
  # (the empty lines are for code that waits for input, such as read("") or
  # Singular's debugger)
  p$write_input(paste0(
    "< ", m2_quote(outer), ";\n", strrep("\n", 100), paste0(singular_rescue(tok), "\n", collapse = "")
  ))
  res <- read_result(p, tok, timeout)
  if (res$state != "done") forget_session("singular", session)

  units <- singular_units(res$output, file, sent, code$starts, p$get_wd())
  if (res$state == "done") {
    errors <- count_errors(units$outputs)
    if (errors && file.exists(printed)) errors <- errors - count_errors(readLines(printed, warn = FALSE))
    res$status <- as.integer(!units$done || errors > 0)
  }
  if (!is.null(code$problem) && units$done) {
    units$outputs[code$at] <- paste0("   ? ", code$problem, "\n")
    units$last <- code$at
    res$status <- 1L
  }
  if (hold) {
    units$outputs <- paste(units$outputs, collapse = "")
    code$starts <- 1L
    units$last <- 1L
  }
  res$output <- paste(units$outputs, collapse = "")
  res$units <- units$outputs
  res$done <- units$last - 1L
  res$lines <- lines
  res$starts <- code$starts
  res$timeout <- timeout
  res$shell <- "singular"
  res
}

# After some errors, Singular's scanner is still inside a string, a block or the
# like, and takes in the end marker too. These lines are only comments, unless
# that's so: then one of them closes what's open, and ends the run. (Each has an
# even number of quotes, to change nothing for the others.)
singular_rescue <- function(tok) {
  many <- strrep(c("}", ")"), 50)
  end <- sprintf('; echo = 0; monitor(""); newline + "%s:end:1"; // ', tok)
  c(
    paste0('// "', end, '"'), paste0("// */", end), paste0("// ", many, end),
    paste0('// "', many, end, '"')
  )
}

# Every error message of Singular's starts with "   ? ". The other text is what it
# prints when it crashes, and then goes on by itself. (As bytes, for Singular may
# cut a line that it quotes in the middle of a character.)
count_errors <- function(x) {
  hits <- lapply(c("   ? ", "please inform the authors"), gregexpr, x, fixed = TRUE, useBytes = TRUE)
  sum(unlist(hits) > 0)
}

# Split a run's output at Singular's marks for the lines of `sent`, which it read
# from `file`: one piece per statement, by the lines the statements start on.
# `done` says whether Singular got to conch's own last line, and `last` is the
# last statement that it read.
singular_units <- function(x, file, sent, starts, dir) {
  tok <- sub("[.]sing$", "", basename(file))
  # (this is how `type` prints a string)
  end <- regexpr(paste0("(// _ string )?", tok, ":done\n"), x, perl = TRUE)
  done <- end != -1
  if (done) x <- substr(x, 1, end - 1)
  # (or else conch's other file goes on, on its third line)
  x <- sub(paste0("(?s)", rx_escape(paste0(file, ".run")), " +[0-9]+[>.] echo = 0;.*"), "", x, perl = TRUE)
  outputs <- character(length(starts))
  m <- gregexpr(paste0(rx_escape(file), " +([0-9]+)[>.] ([^\n]*)\n"), x, perl = TRUE)[[1]]
  # (no mark: Singular never started on the file)
  if (m[1] == -1) {
    outputs[1] <- x
    return(list(outputs = outputs, done = done, last = 1L))
  }
  cs <- attr(m, "capture.start")
  marks <- substring(x, cs, cs + attr(m, "capture.length") - 1)
  dim(marks) <- dim(cs)
  texts <- substring(x, m + attr(m, "match.length"), c(m[-1] - 1L, nchar(x)))

  row <- first <- shift <- unit <- 0L
  for (i in seq_along(texts)) {
    # Singular's own line numbers are off after a block, so go by the text. (It
    # doesn't mark lines while the code has `echo` off.)
    ahead <- match(marks[i, 2], sent[seq_along(sent) > row])
    row <- row + if (is.na(ahead)) 0L else ahead
    own <- row == length(sent)
    label <- as.integer(marks[i, 1])
    if (!own && findInterval(row, starts) != unit) {
      unit <- findInterval(row, starts)
      first <- row
      shift <- row - label
    }
    unit <- max(unit, 1L)
    text <- singular_unecho(texts[i], dir)
    text <- if (own) unfinished_statement(text) else {
      singular_tidy(text, file, first:row, label, shift, sent)
    }
    outputs[unit] <- paste0(outputs[unit], text)
  }
  list(outputs = outputs, done = done, last = unit)
}

# What Singular prints when the code ends in the middle of a statement, and conch's
# own line comes next: maybe the start of a result, and then errors that quote
# that line.
unfinished_statement <- function(x) {
  if (!nzchar(x)) return("")
  lines <- split_lines(x)
  about <- paste0(
    "^   \\? (error occurred in or before |last reserved name was |expected .*-expression)|",
    "^   skipping text from | error at token "
  )
  lines <- c(
    lines[!grepl(about, lines) & nzchar(lines)],
    "   ? the code ends in the middle of a statement (is a `;` missing?)"
  )
  paste0(paste(lines, collapse = "\n"), "\n")
}

# Singular marks the lines of files that the code itself reads with `<` too. Take
# those marks out: they name a file, and quote one of its lines.
singular_unecho <- function(x, dir) {
  hits <- regmatches(x, gregexpr("(?m)^.+? +1[>.] ", x, perl = TRUE))[[1]]
  for (name in unique(sub(" +1[>.] $", "", hits))) {
    path <- path.expand(name)
    if (!grepl("^(/|[A-Za-z]:)", path)) path <- file.path(dir, path)
    if (!file.exists(path) || dir.exists(path)) next
    lines <- readLines(path, warn = FALSE, encoding = "UTF-8")
    mark <- paste0(rx_escape(name), " +[0-9]+[>.] ")
    m <- gregexpr(paste0(mark, "[^\n]*\n"), x, perl = TRUE)
    found <- regmatches(x, m)[[1]]
    ours <- sub("\n$", "", sub(paste0("^", mark), "", found)) %in% lines
    regmatches(x, m) <- list(ifelse(ours, "", found))
    # (a last line without a newline has its output right after it)
    x <- sub(paste0(mark, rx_escape(lines[length(lines)])), "", x)
  }
  x
}

# Make messages name "STDIN", as they do at Singular's prompt, rather than conch's
# temp file, and give the chunk's line. `rows` are the lines of the statement that
# Singular has read. It called the last one `label`, and the first one `shift` less
# than it is.
singular_tidy <- function(x, file, rows, label, shift, lines) {
  name <- rx_escape(file)
  renumber <- function(x, rx, say) {
    m <- gregexpr(rx, x, perl = TRUE)
    if (m[[1]][1] == -1) return(x)
    part <- function(group) {
      from <- attr(m[[1]], "capture.start")[, group]
      substring(x, from, from + attr(m[[1]], "capture.length")[, group] - 1L)
    }
    quoted <- part("quoted")
    more <- list(rows = rows, label = label, shift = shift, lines = lines)
    regmatches(x, m) <- list(say(mapply(singular_row, as.integer(part("n")), quoted, MoreArgs = more), quoted))
    x
  }
  x <- renumber(
    x, paste0(name, " line (?<n>-?[0-9]+): `(?<quoted>[^\n]*)`"),
    function(row, quoted) sprintf("STDIN line %d: `%s`", row, quoted)
  )
  # (warnings: "// ** redefining x (int x = 1;) <file>:<line>")
  x <- renumber(
    x, paste0("\\((?<quoted>[^\n]*)\\) ", name, ":(?<n>[0-9]+)"),
    function(row, quoted) sprintf("(%s) STDIN:%d", quoted, row)
  )
  # (the debugger lists the files that led to a place, conch's other one too)
  x <- gsub(paste0("-- called from ", name, "[.]run:[0-9]+ --\n-- called from STDIN:[0-9]+ --\n"), "", x)
  gsub(file, "STDIN", x, fixed = TRUE)
}

# The line of the chunk that a message is about. Singular counts the lines of a
# block its own way, but its message quotes the end of the line.
singular_row <- function(n, quoted, rows, label, shift, lines) {
  last <- rows[length(rows)]
  if (n == label) return(last)
  # (past the last mark, the code has turned `echo` off)
  if (n > label) rows <- last:length(lines)
  same <- rows[endsWith(lines[rows], quoted)]
  if (!nzchar(trimws(quoted)) || !length(same)) return(last)
  same[which.min(abs(same - n - shift))]
}

# Singular's words, as its scanner (Singular/scanner.ll in its source) sees them,
# with the parts that can span lines taken whole. In a block, only quotes and
# braces count, even in a comment, unless that directly follows one of them.
singular_words <- function() {
  name <- "[@a-zA-Z'][@a-zA-Z'0-9_]*+"
  whole <- "(?![@a-zA-Z'0-9_])"
  string <- '"(?>\\\\[\\\\"]|[^"])*+"'
  round <- '(?<round>\\((?>[^()"]++|"[^"]*+"|(?&round))*+\\))'
  proc <- paste0("proc[ \t]++", name, "[ \t]*+(?=\\()")
  help <- paste0("(?:(?:help|example)", whole, "|\\?)")
  loop <- paste0("(?:for|while)", whole)
  paste0(
    "(?s)(?<blank>[ \t\r]++|//[^\n]*+|/\\*.*?\\*/)|(?<line>\n)|(?<end>;)|",
    "(?<block>\\{(?>//[^\n{}\"]*+[{}\"][^\n]*+|[^{}\"]++|", string, "|(?&block))*+\\})|",
    "(?<word>", string, "|(?:", loop, '(?>[^()"]++|"[^"]*+")*+|', proc, ")", round, "|",
    help, "[ \t\n]*+(?:(?=;)|[^;\n]++))|",
    "(?<open>(?:[\"{]|/\\*|", loop, "|", proc, "|", help, ").*+)|",
    "(?<other>", name, "|[0-9]++[@a-zA-Z'0-9]*+|.)"
  )
}

# Where statements start: on the line after a `;` or a block's `}`, unless an
# `else` or the like goes on with it. Singular's parser can't be asked, but a wrong
# answer here only changes which lines show together. Code that this can't take in
# is one piece. `problem` says what keeps the statement `at` from running: conch
# doesn't send that one, or what's after it.
singular_split <- function(lines) {
  # (a backslash at the end of a line joins the next one to it)
  parts <- enc2utf8(lines)
  slash <- endsWith(parts, "\\")
  parts <- substr(parts, 1, nchar(parts) - slash)
  parts <- paste0(parts, ifelse(slash & seq_along(parts) < length(parts), "", "\n"))
  text <- paste(parts, collapse = "")
  row_of <- function(at) findInterval(at, cumsum(c(1L, nchar(parts))))
  m <- tryCatch(
    gregexpr(singular_words(), text, perl = TRUE)[[1]],
    error = function(e) -1L, warning = function(w) -1L
  )
  if (m[1] == -1) return(list(starts = 1L))
  found <- attr(m, "capture.length")
  kinds <- c("blank", "line", "end", "block", "word", "open", "other")
  # (a group that took no part has length -1)
  kind <- kinds[max.col(found[, kinds, drop = FALSE] > 0, "first")]
  words <- substring(text, m, m + attr(m, "match.length") - 1L)

  starts <- kept <- 1L
  before <- "end"
  for (i in which(kind != "blank")) {
    if (kind[i] == "line") {
      if (before != "other") starts <- c(starts, row_of(m[i]) + 1L)
      next
    }
    if (before == "block" && words[i] %in% c("else", ";", ",", ")")) starts <- starts[seq_len(kept)]
    before <- if (kind[i] %in% c("end", "block")) kind[i] else "other"
    kept <- length(starts)
  }
  code <- list(starts = starts[starts <= length(lines)])

  # Singular would take conch's own lines into a string or block that the code
  # leaves open.
  open <- which(kind == "open")
  if (length(open)) {
    code$at <- length(code$starts)
    code$problem <- sprintf(
      "the code ends inside %s, which starts on line %d",
      switch(substr(words[open], 1, 1),
        "\"" = "a string", "{" = "a {...} block", "/" = "a /*...*/ comment",
        f = , w = , p = "parentheses", "a request for help"
      ), row_of(m[open])
    )
  }
  # And it quits, without a word, at a character such as a curly quote outside of
  # strings and comments.
  rx <- '"(?>\\\\[\\\\"]|[^"])*+"|//[^\n]*+|(?s)/\\*.*?\\*/|(?<odd>[^\\x01-\\x7f])'
  m <- gregexpr(rx, text, perl = TRUE)[[1]]
  odd <- attr(m, "capture.start")
  odd <- odd[odd > 0][1]
  at <- findInterval(row_of(odd), code$starts)
  if (!is.na(odd) && at < (code$at %||% Inf)) {
    code$at <- at
    code$problem <- sprintf(
      "Singular can't read the `%s` on line %d, outside of strings and comments",
      substr(text, odd, odd), row_of(odd)
    )
  }
  code
}

singular_failure <- function(res) {
  switch(res$state,
    timeout = sprintf(paste(
      "singular didn't finish within %s seconds, so conch killed the session;",
      "its variables and other state are gone"
    ), format(res$timeout)),
    died = sprintf(
      "the singular session ended (%s), so its variables and other state are gone",
      if (identical(res$status, 0L)) "`quit` or `exit`" else paste("a crash? its exit status is", res$status)
    ),
    "singular stopped at an error"
  )
}
