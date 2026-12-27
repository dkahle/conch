# Node sessions. The driver in inst/node/ runs the code; driver.R has what it shares with the
# other languages that work this way.

#' Run code in a persistent Node session
#'
#' Sends JavaScript code to a long-lived Node process, so the variables, functions
#' and classes it defines are still there for the next call, along with the modules
#' it loaded. This is what `node` chunks use. The code runs much as in Node's REPL:
#' the value of an expression prints as Node's `util.inspect()` writes it, `await`
#' works outside of functions, and Node's own modules are there by name (`fs`,
#' `path`, ...). Unlike in the REPL, code can declare a `const`, a `let` or a `class`
#' again that earlier code declared, with the same word.
#'
#' `require()` and `import` find files and packages (in `node_modules`) from the
#' folder that the session started in, which is the document's.
#'
#' An error stops the code there. A syntax error means that none of it runs.
#' `process.exit()` ends the session.
#'
#' Before it returns, a call waits for what its code has started, such as timers,
#' requests and child processes, so what callbacks print isn't lost. It doesn't wait
#' for servers, nor for more than 5 seconds after the code's last statement; what
#' comes later shows with the next call. What the code itself awaits can take as long
#' as it likes.
#'
#' Node is found from `options(conch.node = )` (the Node program, or the
#' directory it's installed in), then `node` on the `PATH`, then where Homebrew,
#' Node's own installers, Linux, nvm, fnm and Volta put it. It has to be version
#' 20.12 or newer.
#'
#' @param code JavaScript code, as a string or a character vector of lines.
#' @inheritParams zsh_run
#' @return The exit status: 0, or 1 if there was an error (2 if it was a syntax
#'   error). With `intern = TRUE`, the output lines, with a `"status"` attribute
#'   when the status isn't 0.
#' @export
#' @examples
#' \dontrun{
#' node_run("const shells = ['conch', 'whelk', 'cowrie']")
#' node_run("shells.map(s => s.length)")
#' node_restart()
#' }
node_run <- function(code, session = "default", intern = FALSE,
                     timeout = getOption("conch.timeout", Inf)) {
  finish_run(run_node(as_lines(code), session, timeout), intern)
}

#' @rdname zsh_restart
#' @export
node_restart <- function(session = "default") restart("node", session)

#' The knitr engine for Node chunks
#'
#' Loading conch makes this knitr's `node` engine. Every `node` chunk then runs
#' in one long-lived Node process (see [node_run()]), and each statement's output
#' appears right after its code. (knitr's own `node` engine starts a new Node for
#' each chunk.)
#'
#' These chunks take the options shell chunks do: `session`, `timeout`, `error`
#' and `engine.path` (see [eng_zsh()]). In Quarto, their options go in lines that
#' start with `//|`. They have one of their own:
#'
#' * `values`: whether the values of expressions show, as they do in Node's REPL.
#'   The default is `TRUE`. With `FALSE`, a chunk shows only what it prints, with
#'   `console.log()` and the like, as with knitr's own engine. For a whole document,
#'   use `knitr::opts_chunk$set(values = FALSE)`.
#'
#' Some values never show, because they'd only be in the way: `undefined`, those of
#' assignments, the `true` of `process.stdout.write()`, the promise that `.then()`
#' returns, and what `setTimeout()`, `server.listen()`, `stream.on()` and the like do,
#' which are timers and event emitters. To see an assignment's value, put it in
#' parentheses, as in `(x = 5)`. To see one of the others, use `console.log()`.
#'
#' Output follows the chunk's `comment` option in JavaScript's terms: with a prefix
#' set (knitr's `##`, or `#>`), output lines start with `//` instead, so the code
#' and its output read as valid JavaScript. With `comment: ""` (Quarto's default),
#' output appears as it is.
#'
#' An error stops the chunk, and the render unless `error` is `TRUE`. Then the
#' error shows after the statement that failed, and the code after it shows
#' without output. The same goes for an error in a callback, and for a promise that
#' fails and that nobody handles. Messages are Node's own. They call the code
#' `[eval]`, which is Node's name for code that isn't in a file, and count lines from
#' the top of the chunk; for an error in a function, that's the chunk that defines it.
#'
#' What callbacks print shows at the end of the chunk that started them, if it comes
#' within 5 seconds (see [node_run()]). To have it earlier, or to wait for longer,
#' `await` it.
#'
#' A chunk can use `import x from "y"`, which runs as `await import("y")` does.
#' `export` and TypeScript are syntax errors. Code that reads standard input finds
#' none.
#'
#' @inheritParams eng_zsh
#' @return The chunk's output, for knitr.
#' @export
eng_node <- function(options) eng_shell(options, "node")

cache_node <- function(options) cache_shell(options, "node")

# Where to find Node when neither engine.path nor options(conch.node) says. (An R
# started from the Dock or the Finder doesn't have the folders on its PATH that a
# terminal does.)
node_path <- function(on_path = unname(Sys.which("node")), folders = node_folders()) {
  found <- Filter(nzchar, vapply(c(on_path, folders), node_in, "", USE.NAMES = FALSE))
  if (!length(found)) {
    stop("can't find Node; set `options(conch.node = )` to the path of node", call. = FALSE)
  }
  found[1]
}

node_folders <- function() {
  if (is_windows()) return(file.path(forward_slashes(Sys.getenv("ProgramFiles")), "nodejs"))
  c(
    "/opt/homebrew", "/usr/local", "/usr",
    # (these have a folder for each version)
    newest_node(Sys.glob("~/.nvm/versions/node/v*")),
    newest_node(Sys.glob(c(
      "~/.local/share/fnm/node-versions/v*/installation",
      "~/Library/Application Support/fnm/node-versions/v*/installation"
    ))),
    "~/.volta"
  )
}

# (the version is in the name of one of the folders: v24.1.0)
newest_node <- function(folders) newest_first(folders, sub(".*/v([0-9.]+).*", "\\1", folders))

# The Node a path names: the path itself, or bin/node in an install directory (on
# Windows, node.exe is in the directory itself). "" if there's none.
node_in <- function(path) {
  path <- expand_home(path)
  if (!nzchar(path) || !file.exists(path)) return("")
  if (!dir.exists(path)) return(path)
  inside <- file.path(path, if (is_windows()) c("node.exe", "bin/node.exe") else "bin/node")
  inside <- inside[file.exists(inside) & !dir.exists(inside)]
  if (length(inside)) inside[1] else ""
}

node_args <- function() driver_file("node", "conch.js")

# The environment of a new session, as processx takes it.
node_env <- function() NULL

run_node <- function(lines, session = "default", timeout = Inf, path = NULL, hold = FALSE,
                     values = TRUE) {
  run_driver("node", lines, session, timeout, path, hold, values_field(values))
}
