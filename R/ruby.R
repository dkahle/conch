# Ruby sessions. The driver in inst/ruby/ runs the code; driver.R has what it shares with the
# other languages that work this way.

#' Run code in a persistent Ruby session
#'
#' Sends Ruby code to a long-lived Ruby process, so the variables, methods and
#' classes it defines are still there for the next call, along with the libraries
#' it loaded. This is what `ruby` chunks use. The code runs at Ruby's top level,
#' as a script's does, and the value of an expression prints as `inspect` writes
#' it, as in irb.
#'
#' An error stops the code there. A syntax error means that none of it runs. A
#' `return` outside of a method ends the code quietly, as it ends a script, and
#' `exit` ends the session.
#'
#' Ruby is found from `options(conch.ruby = )` (the Ruby program, or the
#' directory it's installed in), then `ruby` on the `PATH`, then where rbenv, asdf,
#' mise, RVM, Homebrew and the installer for Windows put it. The Ruby that comes with
#' macOS is from 2018, so conch takes that one only if it finds no other. Ruby has
#' to be version 2.6 or newer. It doesn't read your `.irbrc`, so a document renders
#' the same on any machine.
#'
#' @param code Ruby code, as a string or a character vector of lines.
#' @inheritParams zsh_run
#' @return The exit status: 0, or 1 if there was an error (2 if it was a syntax
#'   error). With `intern = TRUE`, the output lines, with a `"status"` attribute
#'   when the status isn't 0.
#' @export
#' @examples
#' \dontrun{
#' ruby_run("words = %w[conch whelk cowrie]")
#' ruby_run("words.map(&:length)")
#' ruby_restart()
#' }
ruby_run <- function(code, session = "default", intern = FALSE,
                     timeout = getOption("conch.timeout", Inf)) {
  finish_run(run_ruby(as_lines(code), session, timeout), intern)
}

#' @rdname zsh_restart
#' @export
ruby_restart <- function(session = "default") restart("ruby", session)

#' The knitr engine for Ruby chunks
#'
#' Loading conch makes this knitr's `ruby` engine. Every `ruby` chunk then runs
#' in one long-lived Ruby process (see [ruby_run()]), and each statement's output
#' appears right after its code. (knitr's own `ruby` engine starts a new Ruby for
#' each chunk.)
#'
#' These chunks take the options shell chunks do: `session`, `timeout`, `error`
#' and `engine.path` (see [eng_zsh()]). They have one of their own:
#'
#' * `values`: whether the values of expressions show, as they do in irb, but
#'   without its `=> `. The default is `TRUE`. With `FALSE`, a chunk shows only what
#'   it prints, with `puts` and the like, as with knitr's own engine. For a whole
#'   document, use `knitr::opts_chunk$set(values = FALSE)`.
#'
#' Some values never show, because they'd only be in the way: those of
#' assignments and definitions, `nil`, what loops such as `each` and `times` return,
#' and those of commands such as `require`, `include`, `p` and `system`. To see one of
#' them, put it in parentheses, as in `(x = 5)`. When statements share a line, only
#' the last one's value shows.
#'
#' An error stops the chunk, and the render unless `error` is `TRUE`. Then the
#' error shows after the statement that failed, and the code after it shows
#' without output. Messages have Ruby's own words. They call the code `-e`, which
#' is Ruby's name for code that isn't in a file, and count lines from the top of
#' the chunk; for an error in a method, that's the chunk that defines it.
#'
#' Code that reads input, with `gets` or `STDIN`, finds none. What a thread prints
#' after its chunk has ended shows in the next one. `at_exit` blocks run if the code
#' calls `exit`, but not when conch ends the session, as at the end of a render.
#'
#' @inheritParams eng_zsh
#' @return The chunk's output, for knitr.
#' @export
eng_ruby <- function(options) eng_shell(options, "ruby")

cache_ruby <- function(options) cache_shell(options, "ruby")

# Where to find Ruby when neither engine.path nor options(conch.ruby) says. (An R
# started from the Dock or the Finder doesn't have the folders on its PATH that a
# terminal does, and Homebrew doesn't put its Ruby on the PATH at all.) The old one
# that macOS has goes last.
ruby_path <- function(on_path = unname(Sys.which("ruby")), folders = ruby_folders()) {
  candidates <- c(on_path, folders)
  apple <- candidates == "/usr/bin/ruby" & Sys.info()[["sysname"]] == "Darwin"
  candidates <- c(candidates[!apple], candidates[apple])
  found <- Filter(nzchar, vapply(candidates, ruby_in, "", USE.NAMES = FALSE))
  if (!length(found)) {
    stop("can't find Ruby; set `options(conch.ruby = )` to the path of ruby", call. = FALSE)
  }
  found[1]
}

ruby_folders <- function() {
  # (the installer for Windows names its folder after the version, as in Ruby34-x64)
  if (is_windows()) return(rev(sort(Sys.glob("C:/Ruby*"))))
  c(
    "~/.rbenv/shims/ruby", "~/.asdf/shims/ruby", "~/.local/share/mise/shims/ruby",
    "~/.rvm/rubies/default", "/opt/homebrew/opt/ruby", "/usr/local/opt/ruby"
  )
}

# The Ruby a path names: the path itself, or bin/ruby in an install directory. "" if
# there's none.
ruby_in <- function(path) {
  path <- expand_home(path)
  if (!nzchar(path) || !file.exists(path)) return("")
  if (!dir.exists(path)) return(path)
  inside <- file.path(path, "bin", exe("ruby"))
  if (file.exists(inside) && !dir.exists(inside)) inside else ""
}

# (The code is in UTF-8, whatever the locale. An R started from the Dock has none.)
ruby_args <- function() c("-EUTF-8", driver_file("ruby", "conch.rb"))

# The environment of a new session, as processx takes it.
ruby_env <- function() NULL

run_ruby <- function(lines, session = "default", timeout = Inf, path = NULL, hold = FALSE,
                     values = TRUE) {
  run_driver("ruby", lines, session, timeout, path, hold, values_field(values), ruby_tidy)
}

# Below the code's own lines, a backtrace has the driver's. Take them out, whether the
# backtrace is Ruby's or the code printed it.
ruby_tidy <- function(outputs, file) {
  driver <- driver_file("ruby", "conch.rb")
  has <- grepl(driver, outputs, fixed = TRUE)
  line <- paste0("(?m)^\\s*(from )?\\Q", driver, "\\E:[0-9]+:in .*(\n|\\z)")
  outputs[has] <- gsub(line, "", outputs[has], perl = TRUE)
  outputs
}
