#' Read a shell variable into R
#'
#' Scalars come back as a string, integer variables as numbers (floats too,
#' in zsh), arrays as character vectors (integer arrays as numbers, in bash),
#' and associative arrays as named character vectors sorted by key. In fish,
#' every variable is a list of strings, and comes back as a character vector.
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
#' @examplesIf .Platform$OS.type == "unix" && nzchar(Sys.which("bash"))
#' bash_run("fruits=(apple fig); declare -i n=3")
#' bash_get("fruits")
#' bash_get("n")
#' bash_restart()
#' @examplesIf .Platform$OS.type == "unix" && nzchar(Sys.which("fish"))
#' fish_run("set fruits apple fig")
#' fish_get("fruits")
#' fish_restart()
zsh_get <- function(name, session = "default") get_var(name, "zsh", session)

#' @rdname zsh_get
#' @export
bash_get <- function(name, session = "default") get_var(name, "bash", session)

#' @rdname zsh_get
#' @export
fish_get <- function(name, session = "default") get_var(name, "fish", session)

# Code that writes the variable's type, then its values, NUL-terminated, to a
# file: values can hold newlines, and the session's own output may include
# `set -x` traces. %1$s is the name and %2$s the file. zsh's runs in an
# anonymous function, bash's in a subshell, so neither leaves anything behind.
get_code <- list(
  zsh = paste(sep = "\n",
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
  ),
  # `declare -p` starts with the variable's attributes, e.g. "declare -ai x=...".
  bash = paste(sep = "\n",
    "(",
    "  set +eu",
    "  __conch_t=$(builtin declare -p %1$s 2>/dev/null) || builtin exit 0",
    "  __conch_t=${__conch_t#declare -}",
    "  __conch_t=${__conch_t%%%% *}",
    "  case $__conch_t in",
    "    *A*)",
    "      builtin printf '%%s\\0' association",
    "      for __conch_k in \"${!%1$s[@]}\"; do",
    "        builtin printf '%%s\\0' \"$__conch_k\" \"${%1$s[$__conch_k]}\"",
    "      done ;;",
    "    *a*)",
    "      case $__conch_t in",
    "        *i*) builtin printf '%%s\\0' integer_array ;;",
    "        *) builtin printf '%%s\\0' array ;;",
    "      esac",
    "      if (( ${#%1$s[@]} )); then builtin printf '%%s\\0' \"${%1$s[@]}\"; fi ;;",
    "    *)",
    "      [[ -n ${%1$s+set} ]] || builtin exit 0",
    "      case $__conch_t in",
    "        *i*) builtin printf '%%s\\0' integer ;;",
    "        *) builtin printf '%%s\\0' scalar ;;",
    "      esac",
    "      builtin printf '%%s\\0' \"$%1$s\" ;;",
    "  esac >%2$s",
    ") 2>/dev/null"
  ),
  # (every variable is a list)
  fish = paste(sep = "\n",
    "if builtin set -q %1$s",
    "  begin",
    "    builtin printf '%%s\\0' list",
    "    if builtin set -q %1$s[1]; builtin printf '%%s\\0' $%1$s; end",
    "  end >%2$s",
    "end"
  )
)

get_var <- function(name, shell, session) {
  check_name(name, shell)
  file <- tempfile("conch-get")
  remote <- get_remote(shell, session)
  if (is.null(remote)) {
    on.exit(unlink(file), add = TRUE)
  } else {
    get_session(shell, session) # (its folder there is new with each connection)
    file <- file.path(remote$dir, basename(file))
  }
  res <- run_code(sprintf(get_code[[shell]], name, quote_in(shell, file)), shell, session)
  if (res$state != "done" || res$status != 0) {
    stop(failure(res), with_output(res$output), call. = FALSE)
  }
  vals <- if (is.null(remote)) read_nul(file) else split_nul(download(remote, file))
  type <- sub("-.*", "", vals[1])
  if (is.na(type) || !nzchar(type)) {
    stop(shell, " variable `", name, "` is not set", call. = FALSE)
  }
  vals <- vals[-1]
  switch(type,
    association = {
      out <- vals[c(FALSE, TRUE)]
      names(out) <- vals[c(TRUE, FALSE)]
      out[order(names(out))]
    },
    integer = ,
    integer_array = as_integer(vals),
    float = as.numeric(vals),
    vals
  )
}

#' Set shell variables from R
#'
#' Length-one vectors become scalars, longer (or empty) vectors become arrays,
#' and named vectors become associative arrays (which bash has from version
#' 4). In fish, every variable is a list, and there are no associative arrays,
#' so a named vector is an error. Values are converted to text, and numbers are
#' written out in full, never in scientific notation.
#'
#' @param ... Named values, e.g. `zsh_set(n = 3, files = c("a.csv", "b.csv"))`.
#' @param .session Session name.
#' @return `NULL`, invisibly.
#' @export
#' @examplesIf nzchar(Sys.which("zsh"))
#' zsh_set(n = 3, fruits = c("apple", "fig"))
#' zsh_run('for i in {1..$n}; do print -r -- "$i: $fruits"; done')
#' zsh_restart()
#' @examplesIf .Platform$OS.type == "unix" && nzchar(Sys.which("bash"))
#' bash_set(n = 3, fruits = c("apple", "fig"))
#' bash_run('for ((i = 1; i <= n; i++)); do echo "$i: ${fruits[*]}"; done')
#' bash_restart()
#' @examplesIf .Platform$OS.type == "unix" && nzchar(Sys.which("fish"))
#' fish_set(n = 3, fruits = c("apple", "fig"))
#' fish_run('for i in (seq $n); echo "$i: $fruits"; end')
#' fish_restart()
zsh_set <- function(..., .session = "default") set_vars(list(...), "zsh", .session)

#' @rdname zsh_set
#' @export
bash_set <- function(..., .session = "default") set_vars(list(...), "bash", .session)

#' @rdname zsh_set
#' @export
fish_set <- function(..., .session = "default") set_vars(list(...), "fish", .session)

set_vars <- function(vals, shell, session) {
  if (length(vals) == 0) return(invisible())
  nms <- names(vals)
  if (is.null(nms) || any(!nzchar(nms))) {
    stop("every value needs a name, as in ", shell, "_set(x = 1)", call. = FALSE)
  }
  code <- character()
  for (nm in nms) {
    check_name(nm, shell)
    x <- vals[[nm]]
    if (is.factor(x)) x <- as.character(x)
    if (!is.atomic(x) || is.null(x)) {
      stop("`", nm, "` must be an atomic vector", call. = FALSE)
    }
    if (anyNA(x)) {
      stop("`", nm, "` has missing values, which ", shell, " can't hold", call. = FALSE)
    }
    code <- c(code, switch(shell, zsh = set_zsh, bash = set_bash, fish = set_fish)(nm, x, quote_in(shell, as_text(x))))
  }
  if (shell == "bash") code <- c(code, "builtin unset __conch_t")
  res <- run_code(code, shell, session)
  if (res$state != "done" || res$status != 0) {
    stop(failure(res), with_output(res$output), call. = FALSE)
  }
  invisible()
}

# Unset first when the type changes, except for special variables (like
# path) and exported scalars, which would lose their special behaviour.
set_zsh <- function(nm, x, v) {
  if (!is.null(names(x))) {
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
  }
}

# bash can't turn an array into a scalar or an indexed array into an
# associative one, so unset those; it only needs to drop the integer
# attribute (which would do arithmetic on the value) to keep exports.
# (`nm` is a checked name, so pasting it into the code is safe.)
set_bash <- function(nm, x, v) {
  flags <- paste0(
    "__conch_t=$(builtin declare -p ", nm, " 2>/dev/null) || builtin :; ",
    "__conch_t=${__conch_t#declare -}; __conch_t=${__conch_t%% *}"
  )
  if (!is.null(names(x))) {
    keys <- paste0("[", sh_quote(names(x)), "]=", v)
    c(
      paste(
        "if ((BASH_VERSINFO[0] < 4)); then builtin echo",
        "\"bash $BASH_VERSION has no associative arrays\" >&2; builtin return 1; fi"
      ),
      paste("builtin unset", nm),
      paste("builtin declare -A", nm),
      paste0(nm, "=(", paste(keys, collapse = " "), ")")
    )
  } else if (length(x) == 1) {
    c(
      flags,
      sprintf("case $__conch_t in *[aA]*) builtin unset %1$s ;; *i*) builtin declare +i %1$s ;; esac", nm),
      paste0(nm, "=", v)
    )
  } else {
    c(
      flags,
      sprintf("case $__conch_t in *A*) builtin unset %1$s ;; *i*) builtin declare +i %1$s ;; esac", nm),
      paste0(nm, "=(", paste(v, collapse = " "), ")")
    )
  }
}

# (An existing variable stays exported if it was.)
set_fish <- function(nm, x, v) {
  if (!is.null(names(x))) {
    stop("`", nm, "` has names, and fish has no associative arrays to hold them", call. = FALSE)
  }
  paste(c("builtin set", nm, v), collapse = " ")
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
  split_nul(readBin(file, "raw", n))
}

split_nul <- function(bytes) {
  ends <- which(bytes == as.raw(0))
  starts <- c(1L, ends[-length(ends)] + 1L)
  out <- vapply(seq_along(ends), function(i) {
    if (ends[i] > starts[i]) rawToChar(bytes[starts[i]:(ends[i] - 1L)]) else ""
  }, "")
  Encoding(out) <- "UTF-8"
  out
}
