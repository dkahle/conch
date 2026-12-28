# Sage sessions. The driver in inst/sage/ runs the code; driver.R has what it shares with the
# other languages that work this way.

#' Run code in a persistent Sage session
#'
#' Sends Sage code to a long-lived Sage process, so variables, rings and
#' functions it defines are still there for the next call. This is what `sage`
#' chunks use. (See [eng_sage()] for how a session differs from Sage's prompt.)
#'
#' Sage is found from `options(conch.sage = )` (the Sage program, or the app or
#' directory it's installed in), then `sage` on the `PATH`, then the places
#' where its installers put it:
#'
#' * macOS: the app (`brew install --cask sage`, or the installer from
#'   <https://github.com/3-manifolds/Sage_macOS/releases>).
#' * Linux and macOS: conda-forge's `sage`, in an environment whose name starts
#'   with "sage" (`conda create -n sage -c conda-forge sage`). Debian has a
#'   `sagemath` package too, but some versions of Ubuntu, 26.04 among them,
#'   don't.
#' * Windows: Sage only runs in WSL there, so R has to run in WSL as well.
#'
#' Sage takes a few seconds to start (once per session), and its first start on
#' a computer can take more than a minute. For the call that starts a session,
#' `timeout` covers the start, and then the code.
#'
#' @param code Sage code, as a string or a character vector of lines.
#' @inheritParams zsh_run
#' @param form How values print; see [eng_sage()]. `NULL` means
#'   `getOption("conch.sage.form", "standard")`.
#' @return The exit status: 0, or 1 if there was an error. With `intern = TRUE`,
#'   the output lines, with a `"status"` attribute when the status isn't 0.
#' @export
#' @examples
#' \dontrun{
#' sage_run("factor(2^64 - 1)")
#' sage_run("R.<x, y> = QQ[]")
#' sage_run("R.ideal(x^2 + y^2 - 1, x - y).groebner_basis()")
#' sage_run("latex(integrate(sqrt(x), x))", intern = TRUE)
#' sage_restart()
#' }
sage_run <- function(code, session = "default", intern = FALSE,
                     timeout = getOption("conch.timeout", Inf), form = NULL) {
  opts <- list(form = sage_form(form))
  finish_run(run_sage(as_lines(code), session, timeout, opts = opts), intern)
}

#' @rdname zsh_restart
#' @export
sage_restart <- function(session = "default") restart("sage", session)

#' The knitr engine for Sage chunks
#'
#' Loading conch makes this knitr's `sage` engine. Every `sage` chunk then runs
#' in one long-lived Sage process (see [sage_run()]), and each statement's
#' output appears right after its code.
#'
#' The code means what it does at Sage's prompt: `2^10` is a power, `1/2` is
#' exact, `R.<x> = QQ[]` and `f(x) = x^2` work, everything in Sage is there
#' without an import, and `x` is a variable. The value of a statement that is
#' only an expression shows as at the prompt, and its lines are as long as R's
#' `width` option allows. A `;` at the end of the line hides it. What only the
#' prompt has isn't there: IPython's magics (`%time`, `!ls`, `f?`), and what
#' your `init.sage` defines, since conch doesn't read it. (`time` before a
#' statement works.) The code is colored as Python, unless the chunk option
#' `lang` says otherwise.
#'
#' Besides the options shell chunks take (`session`, `timeout`, `error`,
#' `engine.path`, see [eng_zsh()]), these chunks understand `form`: how values
#' print, `"standard"` (the default, as at the prompt), `"ascii_art"` or
#' `"unicode_art"` (drawn with characters, in 2D), or `"tex"` (typeset as
#' display math). `options(conch.sage.form = )` changes the default. With
#' `"standard"`, `show(v)` typesets one value, as in a notebook.
#'
#' Plots become the document's figures: a plot that is a statement's value,
#' `show(P)`, `P.show()`, and matplotlib's figures, at `plt.show()` or, if
#' they're still open, at the end of the chunk. They follow the chunk options
#' `fig.width`, `fig.height`, `dpi`, `dev` (PNG, SVG, PDF or JPEG), `fig.cap`
#' and so on, unless the code sets its own `figsize` or `dpi`. A plot's
#' empty margins are trimmed, so it comes out a little smaller than that. 3D plots
#' show as still pictures, as PNG (or JPEG). Animations show as GIFs, if Sage
#' finds ImageMagick or FFmpeg, which it needs to make them.
#'
#' An error stops the chunk (and the render, unless `error` is `TRUE`), and
#' shows as Python's do, with lines counted from the start of the chunk, and
#' without the steps inside Sage. If there's a syntax error, none of the chunk
#' runs.
#'
#' @inheritParams eng_zsh
#' @return The chunk's output, for knitr.
#' @export
eng_sage <- function(options) eng_shell(options, "sage")

cache_sage <- function(options) cache_shell(options, "sage")

# Where to find Sage when neither engine.path nor options(conch.sage) says. An R that was
# started from the Dock has a short PATH, so look where the installers put it as well.
sage_path <- function() {
  candidates <- c(unname(Sys.which("sage")), "/usr/local/bin/sage", mac_sages(), conda_sages())
  found <- Filter(nzchar, vapply(candidates, sage_in, "", USE.NAMES = FALSE))
  if (!length(found)) {
    stop(
      "can't find Sage; set `options(conch.sage = )` to the path of sage",
      if (is_windows()) " (on Windows, Sage only runs in WSL, so R has to run in WSL as well)",
      call. = FALSE
    )
  }
  found[1]
}

# The Mac apps, SageMath-<version>.app, newest first.
mac_sages <- function(dirs = c("/Applications", "~/Applications")) {
  newest_first(Sys.glob(file.path(path.expand(dirs), "SageMath*.app")))
}

# conda's environments for Sage: ~/miniforge3/envs/sage, and the like.
conda_sages <- function(dirs = c("~", "/opt", "/opt/homebrew/Caskroom", "/usr/local/Caskroom")) {
  homes <- c(
    "miniforge3", "mambaforge", "miniconda3", "anaconda3", "miniforge/base", "miniconda/base"
  )
  roots <- file.path(rep(path.expand(dirs), each = length(homes)), homes)
  roots <- c(roots, path.expand(c("~/micromamba", "~/.local/share/mamba")))
  newest_first(Sys.glob(file.path(roots, "envs", "sage*")))
}

# The Sage a path names: the path itself, or the program in an app or install directory. "" if
# there's none.
sage_in <- function(path) {
  path <- path.expand(path)
  if (!nzchar(path) || !file.exists(path)) return("")
  if (!dir.exists(path)) return(path)
  inside <- file.path(path, c(
    "Contents/Frameworks/Sage.framework/Versions/Current/venv/bin/sage", "bin/sage", "sage"
  ))
  c(inside[file.exists(inside) & !dir.exists(inside)], "")[1]
}

sage_args <- function() driver_file("sage", "conch.py")

# conda's Sage only finds the programs next to it (GAP, for one) with its folder on the PATH, as
# in an activated environment.
sage_env <- function(program = NULL, tok = "conch") {
  path <- Sys.getenv("PATH")
  if (!is.null(program)) {
    bin <- dirname(normalizePath(program))
    if (!bin %in% strsplit(path, ":", fixed = TRUE)[[1]]) path <- paste0(bin, ":", path)
  }
  c("current", PATH = path, CONCH_TOKEN = tok)
}

# Start Sage, and wait until it's ready: it takes a while, and what it says meanwhile isn't the
# chunk's output.
start_sage <- function(session, path, timeout) {
  tok <- basename(tempfile("conch"))
  program <- shell_path("sage", path)
  p <- processx::process$new(
    program, sage_args(), env = sage_env(program, tok),
    stdin = "|", stdout = "|", stderr = "2>&1",
    wd = getwd(), cleanup = TRUE, cleanup_tree = TRUE
  )
  out <- ""
  start <- Sys.time()
  repeat {
    p$poll_io(200)
    new <- p$read_output()
    out <- paste0(out, new)
    if (grepl(paste0("\n", tok, ":ready\n"), out, fixed = TRUE)) break
    problem <- if (!nzchar(new) && !p$is_alive()) {
      sprintf("%s exited with status %d as it started", program, p$get_exit_status())
    } else if (as.numeric(difftime(Sys.time(), start, units = "secs")) > timeout) {
      sprintf(paste(
        "Sage didn't start within %s seconds. Its first start on a computer can take more than",
        "a minute, so run `sage` once in a terminal, or give the chunk a longer `timeout`"
      ), format(timeout))
    }
    if (!is.null(problem)) {
      try(p$kill_tree(), silent = TRUE)
      p$kill()
      stop(problem, with_output(out), call. = FALSE)
    }
  }
  assign(session, p, envir = sessions$sage)
  p
}

sage_form <- function(form = NULL) {
  form <- form %||% getOption("conch.sage.form", "standard")
  ok <- is.character(form) && length(form) == 1 &&
    form %in% c("standard", "ascii_art", "unicode_art", "tex")
  if (!ok) stop('`form` must be "standard", "ascii_art", "unicode_art" or "tex"', call. = FALSE)
  form
}

sage_opts <- function(options) c(form = sage_form(options$form), matlab_opts(options))

run_sage <- function(lines, session = "default", timeout = Inf, path = NULL, hold = FALSE,
                     opts = list(form = "standard")) {
  fields <- c(
    as.integer(getOption("width", 80L)), opts$form, opts$figures %||% "", opts$dev %||% "png",
    sprintf("%.10g", c(opts$fig.width %||% 7, opts$fig.height %||% 7, opts$dpi %||% 72))
  )
  # Messages name "<stdin>", as at Python's prompt, rather than conch's name for the chunk, even
  # in functions that earlier chunks defined.
  tidy <- function(outputs, file) gsub("<conch[0-9a-f]+>", "<stdin>", outputs)
  res <- run_driver("sage", lines, session, timeout, path, hold, fields, tidy)
  res$fig_dir <- opts$figures
  res
}
