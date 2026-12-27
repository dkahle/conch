# Tools for the tests of vhs chunks.

# A stand-in for vhs, which needs neither a terminal nor ffmpeg. It keeps the
# tape it gets, and types what the tape types into the shell that VHS would
# start, over a pipe; `ran()` gives what came out. It writes a file that isn't
# a video.
fake_vhs <- r"---(#!/bin/bash
here=$(cd "$(dirname "$0")" && pwd)
echo "$*" >>"$here/calls"
if [[ $1 == validate ]]; then
  if grep -n Bogus "$2" >"$here/bad"; then
    # (VHS wraps a long path, after a hyphen if it can)
    printf '\033[1m┌──────┐\n│ %s │\n│ %s │\n└──────┘\033[0m\n' "${2%-*}-" "${2##*-}" >&2
    printf '  %s │ Bogus\n      ^^^^^ Invalid command: Bogus\n\n' "$(cut -d: -f1 "$here/bad")" >&2
    echo 'invalid tape file(s)'
    exit 1
  fi
  exit 0
fi
while (( $# > 1 )); do
  if [[ $1 == -o ]]; then out=$2; shift; fi
  shift
done
cp "$1" "$here/tape"
echo "File: $1" >&2
if grep -q Fail "$1"; then echo 'could not do it' >&2; echo 'recording failed'; exit 1; fi
if grep -q Hang "$1"; then sleep 60; fi
[[ -n $out ]] || out=$(sed -n 's/^Screenshot "\(.*\)"$/\1/p' "$1")
while IFS= read -r line; do
  case $line in
    Type*) line=${line#*[\"\`]}; printf '%s' "${line%[\"\`]*}" ;;
    Enter*) echo ;;
  esac
done <"$1" >"$here/typed"
shell=$(sed -n 's/^Set Shell //p' "$1" | tail -1)
case $shell in
  bash) PS1='> ' bash --noprofile --norc --login +o history -i ;;
  zsh) PROMPT='> ' zsh --histnostore --no-rcs -i ;;
  # (fish reads all of a pipe before it runs any of it, and wants a terminal for -i)
  fish) fish --login --no-config --private -C 'function fish_prompt; echo -n "> "; end' ;;
esac <"$here/typed" >"$here/ran" 2>"$here/messages"
echo "not really a recording" >"$out"
)---"

local_fake_vhs <- function(env = parent.frame()) {
  skip_on_os("windows") # which can't run a shell script as a program
  dir <- normalizePath(withr::local_tempdir(.local_envir = env))
  path <- file.path(dir, "vhs")
  writeLines(enc2utf8(fake_vhs), path, useBytes = TRUE)
  Sys.chmod(path, "755")
  withr::local_options(conch.vhs = path, conch.vhs.settings = NULL, .local_envir = env)
  read <- function(name) {
    file <- file.path(dir, name)
    if (file.exists(file)) readLines(file, encoding = "UTF-8", warn = FALSE) else character()
  }
  list(
    dir = dir, tape = function() read("tape"), calls = function() read("calls"),
    messages = function() paste(read("messages"), collapse = "\n"),
    # what ran after the setup cleared the screen
    ran = function() {
      x <- read("ran")
      at <- grep("\033[3J", x, fixed = TRUE)
      if (length(at)) c(sub(".*\033\\[3J", "", x[at[1]]), x[-seq_len(at[1])]) else x
    }
  )
}

# Knit as rmarkdown and Quarto do for a format.
local_format <- function(to, quarto = FALSE, env = parent.frame()) {
  old <- knitr::opts_knit$get(c("rmarkdown.pandoc.to", "quarto.version"))
  withr::defer(knitr::opts_knit$set(old), envir = env)
  knitr::opts_knit$set(rmarkdown.pandoc.to = to, quarto.version = if (quarto) "1.9.0")
}

tape_chunk <- function(..., options = "") {
  paste0("```{vhs", if (nzchar(options)) ", ", options, "}\n", paste(c(...), collapse = "\n"), "\n```")
}

# Lines of code for a tape to type
type_lines <- function(...) as.vector(rbind(paste0("Type `", c(...), "`"), "Enter"))

# It needs ffmpeg, and a terminal, which a sandbox may not let it have. The
# skip says what went wrong. Once per test run.
skip_if_no_vhs <- function() {
  skip_on_cran()
  if (is.null(the_tests$vhs)) {
    the_tests$vhs <- tryCatch(
      {
        out <- normalizePath(tempfile(fileext = ".mp4"), winslash = "/", mustWork = FALSE)
        tape <- tempfile(fileext = ".tape")
        writeLines(c("Set Shell bash", "Type \"a\"", "Sleep 200ms"), tape)
        res <- run_vhs(vhs_path(), c("-o", out, tape), timeout = 60)
        if (file.exists(out)) "" else vhs_messages(res)
      },
      error = function(e) conditionMessage(e)
    )
  }
  skip_if(nzchar(the_tests$vhs), paste("no working vhs:", the_tests$vhs))
}

# What was on the screen, from VHS's own text output, which has a copy of the
# screen after each command.
record_text_of <- function(lines, options = "", dir = withr::local_tempdir(.local_envir = parent.frame())) {
  knit_text(tape_chunk("Output \"screen.txt\"", lines, options = options), dir)
  paste(readLines(file.path(dir, "screen.txt"), encoding = "UTF-8", warn = FALSE), collapse = "\n")
}
