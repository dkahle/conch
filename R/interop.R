#' Read a zsh variable into R
#'
#' Scalars come back as a string, integer and float variables as numbers,
#' arrays as character vectors, and associative arrays as named character
#' vectors sorted by key.
#'
#' @param name Variable name.
#' @inheritParams zsh_run
#' @return The variable's value. It's an error if the variable isn't set.
#' @export
#' @examplesIf nzchar(Sys.which("zsh"))
#' zsh_run("fruits=(apple fig); typeset -i n=3")
#' zsh_get("fruits")
#' zsh_get("n")
#' zsh_restart()
zsh_get <- function(name, session = "default") {
  check_name(name)
  file <- tempfile("conch-get")
  on.exit(unlink(file), add = TRUE)
  # Write the type, then the values, NUL-terminated, to a file: values can
  # hold newlines, and the session's own output may include `set -x` traces.
  code <- sprintf(paste(sep = "\n",
    "() {",
    "  emulate -L zsh",
    "  local __conch_t=${(t)%1$s}",
    "  {",
    "    print -rN -- \"$__conch_t\"",
    "    case $__conch_t in",
    "      (association*)",
    "        local __conch_k",
    "        for __conch_k in \"${(@ko)%1$s}\"; do",
    "          print -rN -- \"$__conch_k\" \"${%1$s[$__conch_k]}\"",
    "        done ;;",
    "      (array*) if (( ${#%1$s} )); then print -rN -- \"${%1$s[@]}\"; fi ;;",
    "      (integer*|float*) print -rN -- $(( %1$s )) ;;",
    "      (?*) print -rN -- \"$%1$s\" ;;",
    "    esac",
    "  } >%2$s",
    "}"
  ), name, sh_quote(file))
  res <- run_code(code, session)
  if (res$state != "done" || res$status != 0) {
    stop(failure(res), with_output(res$output), call. = FALSE)
  }
  vals <- read_nul(file)
  type <- sub("-.*", "", vals[1])
  if (is.na(type) || !nzchar(type)) {
    stop("zsh variable `", name, "` is not set", call. = FALSE)
  }
  vals <- vals[-1]
  switch(type,
    association = {
      out <- vals[c(FALSE, TRUE)]
      names(out) <- vals[c(TRUE, FALSE)]
      out
    },
    integer = as_integer(vals),
    float = as.numeric(vals),
    vals
  )
}

#' Set zsh variables from R
#'
#' Length-one vectors become scalars, longer (or empty) vectors become arrays,
#' and named vectors become associative arrays. Values are converted to text,
#' and numbers are written out in full, never in scientific notation.
#'
#' @param ... Named values, e.g. `zsh_set(n = 3, files = c("a.csv", "b.csv"))`.
#' @param .session Session name.
#' @return `NULL`, invisibly.
#' @export
#' @examplesIf nzchar(Sys.which("zsh"))
#' zsh_set(n = 3, fruits = c("apple", "fig"))
#' zsh_run('for i in {1..$n}; do print -r -- "$i: $fruits"; done')
#' zsh_restart()
zsh_set <- function(..., .session = "default") {
  vals <- list(...)
  if (length(vals) == 0) return(invisible())
  nms <- names(vals)
  if (is.null(nms) || any(!nzchar(nms))) {
    stop("every value needs a name, as in zsh_set(x = 1)", call. = FALSE)
  }
  code <- character()
  for (nm in nms) {
    check_name(nm)
    x <- vals[[nm]]
    if (is.factor(x)) x <- as.character(x)
    if (!is.atomic(x) || is.null(x)) {
      stop("`", nm, "` must be an atomic vector", call. = FALSE)
    }
    if (anyNA(x)) {
      stop("`", nm, "` has missing values, which zsh can't hold", call. = FALSE)
    }
    v <- sh_quote(as_text(x))
    # Unset first when the type changes, except for special variables (like
    # path) and exported scalars, which would lose their special behaviour.
    code <- c(code, if (!is.null(names(x))) {
      c(
        sprintf("[[ ${(t)%s-} == *special* ]] || unset %s", nm, nm),
        sprintf("typeset -gA %s", nm),
        sprintf("%s=(%s)", nm, paste(rbind(sh_quote(names(x)), v), collapse = " "))
      )
    } else if (length(x) == 1) {
      c(
        sprintf(paste(
          "[[ ${(t)%1$s-} == (array|association|integer|float)* &&",
          "${(t)%1$s-} != *special* ]] && unset %1$s"
        ), nm),
        sprintf("%s=%s", nm, v)
      )
    } else {
      c(
        sprintf("[[ ${(t)%s-} == *special* ]] || unset %s", nm, nm),
        sprintf("%s=(%s)", nm, paste(v, collapse = " "))
      )
    })
  }
  res <- run_code(code, .session)
  if (res$state != "done" || res$status != 0) {
    stop(failure(res), with_output(res$output), call. = FALSE)
  }
  invisible()
}

as_text <- function(x) {
  if (is.double(x)) {
    return(vapply(x, format, "", scientific = FALSE, digits = 15, USE.NAMES = FALSE))
  }
  as.character(x)
}

as_integer <- function(x) {
  n <- as.numeric(x)
  if (all(abs(n) <= .Machine$integer.max)) as.integer(n) else n
}

# Read NUL-terminated strings written by `print -rN`.
read_nul <- function(file) {
  n <- file.size(file)
  if (is.na(n) || n == 0) return(character())
  bytes <- readBin(file, "raw", n)
  ends <- which(bytes == as.raw(0))
  starts <- c(1L, ends[-length(ends)] + 1L)
  out <- vapply(seq_along(ends), function(i) {
    if (ends[i] > starts[i]) rawToChar(bytes[starts[i]:(ends[i] - 1L)]) else ""
  }, "")
  Encoding(out) <- "UTF-8"
  out
}
