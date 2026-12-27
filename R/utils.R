`%||%` <- function(x, y) if (is.null(x)) y else x

check_name <- function(name, shell) {
  ok <- is.character(name) && length(name) == 1 && !is.na(name) &&
    grepl("^[A-Za-z_][A-Za-z0-9_]*$", name)
  if (!ok) stop("not a valid ", shell, " variable name: ", deparse(name), call. = FALSE)
}

check_session <- function(session) {
  ok <- is.character(session) && length(session) == 1 && !is.na(session) &&
    nzchar(session)
  if (!ok) stop("`session` must be a single non-empty string", call. = FALSE)
}

# Single-quote for the shell. Works whatever quoting options a zsh session
# has set.
sh_quote <- function(x) {
  if (!length(x)) return(character()) # paste0() would give "''"
  paste0("'", gsub("'", "'\\''", x, fixed = TRUE), "'")
}

forward_slashes <- function(path) chartr("\\", "/", path)

# (Up to R 4.5, substring() stops at the millionth character unless told otherwise, and output
# can be longer than that.)
substring <- function(text, first, last = .Machine$integer.max) base::substring(text, first, last)

# tempfile(), as a path that shell code can use too: on Windows, tempfile()
# puts backslashes in it.
temp_path <- function(pattern, fileext = "") {
  path <- tempfile(pattern, fileext = fileext)
  if (is_windows()) forward_slashes(path) else path
}

# Install folders by the version in their name, the newest first: sage-10.10 before sage-10.9,
# and one without a version last.
newest_first <- function(paths, version = basename(paths)) {
  version <- gsub("^[.]|[.]$", "", gsub("[^0-9]+", ".", version))
  version[!nzchar(version)] <- "0"
  paths[order(numeric_version(version), decreasing = TRUE)]
}

# Write code to a file for a session to read. (Given a file's name,
# writeLines() ends the lines with \r\n on Windows, and bash takes the \r as
# part of the code.)
write_code <- function(lines, path) {
  con <- file(path, "wb")
  on.exit(close(con), add = TRUE)
  writeLines(enc2utf8(lines), con, useBytes = TRUE)
}

# Code as a vector of lines, whether it came as lines or as one string.
as_lines <- function(code) {
  code <- paste(as.character(code), collapse = "\n")
  strsplit(paste0(code, "\n"), "\n", fixed = TRUE)[[1]]
}

split_lines <- function(x) {
  if (!nzchar(x)) return(character())
  x <- sub("\n$", "", x)
  if (!nzchar(x)) return("")
  # strsplit() drops trailing empty pieces, so protect them with a sentinel
  out <- strsplit(paste0(x, "\n."), "\n", fixed = TRUE)[[1]]
  out[-length(out)]
}
