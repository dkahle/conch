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
