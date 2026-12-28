# What Node, Ruby, GAP and Sage sessions share. Each runs a program of conch's in its own
# language, a driver in inst/<language>/, which stays in the background: it waits for runs on
# stdin, and keeps what the code defines. For each run, conch writes the code to a file and
# sends the driver one line, with tabs between the fields:
#
#   <tok>  <file>  <what else the language's driver takes>...
#
# (The driver skips empty lines.) It splits the code into statements, and writes, on stdout,
#
#   \n<tok>:starts:<row>,<row>...\n   the lines that the statements start on, before running any
#   \n<tok>:<j>:<status>\n            after the j-th statement: 0, or 1 if it failed
#   \n<tok>:fig:<file>\n              where a figure goes that it drew (see record_pieces())
#   \n<tok>:end:<status>\n            at the end: 0, 1 if it stopped at an error, 2 if it found a
#                                    syntax error and ran nothing, 4 if the driver itself failed
#
# with the statements' own output in between, errors included, in the order it was written. The
# markers don't go through anything that the code can redirect or redefine.

# Run `lines` in a session. Each statement's output comes back separately, in `units`. With
# `hold`, the output comes back as one piece. `tidy` gets the outputs and the code's file, and
# takes out what is conch's.
run_driver <- function(shell, lines, session = "default", timeout = Inf, path = NULL,
                       hold = FALSE, fields = character(), tidy = function(outputs, file) outputs) {
  p <- get_session(shell, session, path, timeout)
  # The file's random name doubles as the token in the markers, as for shells.
  file <- temp_path("conch", fileext = driver_ext(shell))
  on.exit(unlink(file), add = TRUE)
  tok <- sub("[.][a-z]+$", "", basename(file))
  write_code(lines, file)
  p$write_input(paste0(paste(c(tok, file, fields), collapse = "\t"), "\n"))
  res <- read_result(p, tok, timeout)
  # (status 4: the driver failed, so this session can't be trusted)
  if (res$state == "done" && res$status == 4) res$state <- "broken"
  if (res$state != "done") forget_session(shell, session)

  out <- res$output
  early <- ""
  starts <- 1L
  m <- regexpr(paste0("\n", tok, ":starts:[0-9,]*\n"), out, perl = TRUE)
  if (m != -1) {
    found <- sub(".*:starts:", "", trimws(regmatches(out, m)))
    starts <- suppressWarnings(as.integer(strsplit(found, ",", fixed = TRUE)[[1]]))
    # (what a background task printed since the last run)
    early <- substr(out, 1, m - 1)
    out <- substring(out, m + attr(m, "match.length"))
  }
  if (!length(starts) || anyNA(starts)) starts <- 1L
  units <- split_units(out, tok, length(starts))
  outputs <- units$outputs
  outputs[1] <- paste0(early, outputs[1])
  outputs <- tidy(outputs, file)
  if (hold) {
    units$done <- as.integer(units$done == length(starts))
    outputs <- paste(outputs, collapse = "")
    starts <- 1L
  }
  res$output <- record_text(paste(outputs, collapse = ""), tok)
  res$units <- outputs
  res$done <- units$done
  res$lines <- lines
  res$starts <- starts
  res$timeout <- timeout
  res$shell <- shell
  res$tok <- tok
  res
}

driver_ext <- function(shell) switch(shell, node = ".js", ruby = ".rb", gap = ".g", sage = ".sage")

driver_file <- function(...) system.file(..., package = "conch")

# For Node's and Ruby's drivers: whether the values of expressions show.
values_field <- function(values) {
  if (!isTRUE(values) && !isFALSE(values)) {
    stop("the `values` option must be TRUE or FALSE", call. = FALSE)
  }
  as.integer(values)
}

driver_failure <- function(res) {
  name <- res$shell
  switch(res$state,
    timeout = sprintf(paste(
      "%s didn't finish within %s seconds, so conch killed the session;",
      "its variables and other state are gone"
    ), name, format(res$timeout)),
    died = sprintf(paste(
      "the %s session ended with exit status %d (%s, or a crash), so its variables and",
      "other state are gone"
    ), name, res$status, switch(name,
      node = "`process.exit()`", ruby = "`exit`", gap = "`QUIT;`", sage = "`quit`"
    )),
    broken = sprintf("conch's own %s code failed; this version of %s may be too old or too new for it", name, name),
    switch(as.character(res$status),
      "1" = sprintf("%s stopped at an error", name),
      "2" = sprintf("%s found a syntax error, so none of the code ran", name),
      sprintf("%s stopped with status %d", name, res$status)
    )
  )
}
