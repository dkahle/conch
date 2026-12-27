#' The knitr engines for zsh, bash and fish chunks
#'
#' Loading conch makes these knitr's `zsh` and `bash` engines, in place of the
#' built-in ones, which start a new shell for every chunk, and adds one for
#' `fish`, which knitr doesn't have. Every `zsh` chunk then runs in one
#' long-lived zsh process, every `bash` chunk in one long-lived bash process, and
#' every `fish` chunk in one long-lived fish process (see [zsh_run()]).
#'
#' As in R chunks, each command's output appears right after its code. The
#' shell's own parser decides where commands start and end, so a command that
#' spans several lines (a loop, a heredoc, a line ending in `\`) stays
#' together. Use `results: hold` to put all the output after all the code.
#'
#' Besides the usual chunk options (`eval`, `echo`, `include`, `results`,
#' ...), these chunks understand:
#'
#' * `session`: the session to run in, `"default"` unless you say otherwise.
#'   Each name is a separate shell process. [bash_connect()] and
#'   [zsh_connect()] put one on another computer or in a container; there's no
#'   such function for fish yet.
#' * `timeout`: seconds to wait before killing the session. Defaults to
#'   `getOption("conch.timeout", Inf)`.
#' * `error`: as with knitr's built-in shell engines, a non-zero exit status
#'   stops the render unless `error` is `TRUE`.
#' * `engine.path`: the shell to start, e.g. `/opt/homebrew/bin/bash`. It
#'   only matters for the chunk that starts a session. The options
#'   `conch.zsh`, `conch.bash` and `conch.fish` set the default.
#' * `colors`: whether to ask programs for color, `FALSE` unless
#'   `options(conch.colors = TRUE)` says otherwise.
#'
#' Colors and styles that a program prints, as a terminal's escape codes, show
#' in HTML (revealjs slides too) and LaTeX documents. Colors of text are
#' adjusted so they can be read on light and dark pages. Every other format,
#' and a chunk with `results: asis`, gets the text without the codes.
#'
#' Most programs only print colors to a terminal, which a chunk isn't.
#' `colors: true` asks for them anyway while the chunk runs: it sets the
#' environment variables `FORCE_COLOR` and `CLICOLOR_FORCE`, which many
#' programs look for, unsets `NO_COLOR`, and gives `ls`, `grep`, `diff` and
#' `git` the option they need, except where another command reads what they
#' print, as in `ls | wc -l`. It does nothing in a format that can't show
#' colors.
#'
#' On Windows, `bash` chunks run in the bash that comes with Git for Windows,
#' or else in one on the `PATH` (but not WSL's, which conch can't use) or in
#' Rtools's. Give `engine.path` or `conch.bash` the path of another `bash.exe`,
#' or of the folder it's installed in. `zsh` chunks run in the zsh on the
#' `PATH`, or else in MSYS2's (`pacman -S zsh` installs it), and `conch.zsh`
#' names another in the same way. conch can't run `fish` chunks on Windows yet.
#'
#' A cached chunk (`cache: true`) shows its saved output, but conch runs its
#' code again (discarding the output) so later chunks still see its effects.
#'
#' RStudio's button for running one chunk calls these engines too, and shows
#' the output below the chunk (with "Chunk Output Inline" on). Stopping a
#' chunk ends its session. In Positron, use [run_chunk()].
#'
#' @param options Chunk options, from knitr.
#' @return The chunk's output, for knitr.
#' @export
eng_zsh <- function(options) eng_shell(options, "zsh")

#' @rdname eng_zsh
#' @export
eng_bash <- function(options) eng_shell(options, "bash")

#' @rdname eng_zsh
#' @export
eng_fish <- function(options) eng_shell(options, "fish")

eng_shell <- function(options, shell) {
  # (pandoc has no colors for Sage)
  if (shell == "sage") options$lang <- options$lang %||% "python"
  in_rstudio <- in_rstudio_chunk()
  if (in_rstudio) options <- rstudio_options(options)
  if (!isTRUE(options$eval)) {
    if (in_rstudio) return(rstudio_not_run())
    return(knitr::engine_output(options, options$code, ""))
  }
  res <- run_options(options, shell)
  if (!is.null(res$fig_dir)) on.exit(unlink(res$fig_dir, recursive = TRUE), add = TRUE)
  problem <- if ((res$state != "done" || res$status != 0) && !isTRUE(options$error)) failure(res)
  if (!is.null(problem) && !in_rstudio) {
    stop(problem, with_output(strip_codes(res$output)), call. = FALSE)
  }
  outs <- res$units
  if (shell %in% c("zsh", "bash", "fish")) outs <- show_codes(outs, options)
  if (res$state != "done" && is.null(problem)) {
    # note the lost session after the command that was running
    k <- min(res$done + 1L, length(outs))
    outs[k] <- paste0(
      outs[k], if (nzchar(outs[k]) && !endsWith(outs[k], "\n")) "\n",
      "Error: ", failure(res), "\n"
    )
  }
  convert <- if (shell %in% c("mathematica", "macaulay2", "matlab", "octave", "sage")) {
    record_pieces(res, options)
  }
  pieces <- interleave(res$lines, res$starts, outs, options, convert)
  if (shell %in% c("matlab", "octave")) pieces <- matlab_pieces(pieces)
  if (in_rstudio) return(rstudio_output(pieces, options, problem))
  # With a comment prefix set, output reads as comments in the chunk's own
  # language: Macaulay2's and Lean's start with --, MATLAB's with %, and Singular's and
  # Node's with //.
  if (shell == "mathematica" && output_commented(options)) {
    pieces <- lapply(pieces, function(p) if (is_text(p)) wl_comment(p) else p)
    options$comment <- ""
  }
  if (shell %in% c("macaulay2", "lean") && output_commented(options)) options$comment <- "--"
  if (shell == "matlab" && output_commented(options)) options$comment <- "%"
  if (shell %in% c("singular", "node") && output_commented(options)) options$comment <- "//"
  out <- knitr::engine_output(options, out = pieces)
  if (shell %in% c("sage", "node") && isTRUE(options$collapse)) {
    out <- join_blocks(out, options$lang %||% "javascript") # (knitr's name for Node's language)
  }
  color_blocks(out)
}

# With `collapse` on, knitr joins a chunk's blocks if they're in the engine's language. It
# doesn't take the `lang` option into account, so do the same for that.
join_blocks <- function(x, lang) {
  rx <- sprintf("\n([`~]{3,})\n+\\1((\\{[.]| )?\\Q%s\\E[^\n]*)?\n", tolower(lang))
  gsub(rx, "\n", paste(x, collapse = ""), perl = TRUE)
}

output_commented <- function(options) {
  comment <- options$comment
  is.character(comment) && length(comment) == 1 && !is.na(comment) && nzchar(comment) &&
    !identical(options$results, "asis")
}

run_options <- function(options, shell) {
  path <- options$engine.path
  # (a wolfram chunk takes a path set for mathematica too)
  if (is.list(path)) path <- path[[options$engine]] %||% path[[shell]]
  lines <- as_lines(options$code)
  session <- options$session %||% "default"
  timeout <- options$timeout %||% getOption("conch.timeout", Inf)
  # results: hold puts all the output after all the code, as one piece
  hold <- identical(options$results, "hold")
  if (shell == "mathematica") {
    return(run_wolfram(lines, session, timeout, path, wolfram_opts(options), hold = hold))
  }
  if (shell == "macaulay2") {
    return(run_m2(lines, session, timeout, path, list(form = m2_form(options$form)), hold = hold))
  }
  if (shell %in% c("matlab", "octave")) {
    return(run_matlab(lines, session, timeout, path, matlab_opts(options), hold, shell))
  }
  if (shell == "lean") {
    return(run_lean(lines, session, timeout, path, list(goals = lean_goals(options$goals)), hold = hold))
  }
  if (shell == "singular") return(run_singular(lines, session, timeout, path, hold = hold))
  if (shell %in% c("node", "ruby")) {
    run <- if (shell == "node") run_node else run_ruby
    return(run(lines, session, timeout, path, hold = hold, values = options$values %||% TRUE))
  }
  if (shell == "gap") return(run_gap(lines, session, timeout, path, hold = hold))
  if (shell == "sage") return(run_sage(lines, session, timeout, path, hold, sage_opts(options)))
  cmds <- command_starts(lines, shell, path, session, timeout)
  if (hold) cmds$starts <- 1L
  run_code(
    lines, shell, session,
    timeout = timeout, path = path, starts = cmds$starts, complete = cmds$complete,
    color = asks_color(options)
  )
}

# The chunk as knitr's engine_output() takes it from evaluate(): each
# command's code followed by its output, as for R chunks. Code that prints
# nothing joins the code after it, and output with no code shown in between
# (echo: false) joins the output before it. `convert` turns a command's
# output into a list of pieces, when it can hold more than text (figures).
# The code stays a vector of lines, so knitr's strip.white can drop the
# blank lines that start or end a piece: it does unless collapse is on,
# when a blank line before a command separates it from the output above.
interleave <- function(lines, starts, outputs, options, convert = NULL) {
  shown <- if (isFALSE(options$echo)) {
    rep(FALSE, length(lines))
  } else if (is.numeric(options$echo)) {
    # (as an index, as knitr takes it, so negative numbers drop lines)
    seq_along(lines) %in% seq_along(lines)[options$echo]
  } else {
    rep(TRUE, length(lines))
  }
  ends <- c(starts[-1] - 1L, length(lines))
  pieces <- list()
  src <- character()
  add_source <- function() {
    if (length(src)) {
      pieces[[length(pieces) + 1]] <<- structure(list(src = src), class = "source")
    }
    src <<- character()
  }
  for (k in seq_along(starts)) {
    idx <- starts[k]:ends[k]
    src <- c(src, lines[idx][shown[idx]])
    out <- if (is.null(convert)) outputs[k][nzchar(outputs[k])] else convert(outputs[k])
    if (length(out)) add_source()
    for (o in out) {
      last <- length(pieces)
      if (last && is_text(o) && is_text(pieces[[last]])) {
        pieces[[last]] <- paste0(pieces[[last]], o)
      } else {
        pieces[[last + 1]] <- o
      }
    }
  }
  add_source()
  pieces
}

# Plain output text, as opposed to a figure or asis output (which are
# character vectors too, with a class).
is_text <- function(x) is.character(x) && is.null(oldClass(x))

# The records the Wolfram kernel, M2 and MATLAB write into their output, on
# lines of their own: a figure, "\n<tok>:fig:<file>\n", or a result as TeX,
# "\n<tok>:tex:<tex>\n".
record_rx <- function(tok, kind = "fig|tex") paste0("\n", tok, ":(", kind, "):([^\n]*)\n")

# Output with the records turned back into text: TeX as it is, figures
# (which only a chunk asks for) dropped.
record_text <- function(x, tok) {
  x <- gsub(record_rx(tok, "tex"), "\\2\n", x)
  gsub(record_rx(tok, "fig"), "", x)
}

# A function that turns one expression's output into the pieces knitr's
# engine_output() takes: text, figures (moved to the chunk's figure path) and
# display math.
record_pieces <- function(res, options) {
  n <- 0L
  function(x) {
    m <- gregexpr(record_rx(res$tok), x, perl = TRUE)[[1]]
    if (m[1] == -1) return(if (nzchar(x)) list(x) else list())
    cs <- attr(m, "capture.start")
    cl <- attr(m, "capture.length")
    out <- list()
    pos <- 1L
    for (i in seq_along(m)) {
      before <- substr(x, pos, m[i] - 1)
      if (nzchar(before)) out[[length(out) + 1]] <- before
      kind <- substr(x, cs[i, 1], cs[i, 1] + cl[i, 1] - 1)
      val <- substr(x, cs[i, 2], cs[i, 2] + cl[i, 2] - 1)
      out[[length(out) + 1]] <- if (kind == "tex") {
        knitr::asis_output(paste0("\n$$\n", val, "\n$$\n"))
      } else {
        n <<- n + 1L
        place_figure(val, options, n)
      }
      pos <- m[i] + attr(m, "match.length")[i]
    }
    rest <- substr(x, pos, nchar(x))
    if (nzchar(rest)) out[[length(out) + 1]] <- rest
    out
  }
}

# The figure format for knitr's `dev` option.
figure_dev <- function(dev) {
  if (in_rstudio_chunk()) return("png") # (the name that RStudio gives any picture)
  dev <- tolower(as.character(dev %||% "png")[1])
  if (grepl("svg", dev)) return("svg")
  if (grepl("pdf", dev)) return("pdf")
  if (grepl("jpe?g", dev)) return("jpeg")
  "png"
}

place_figure <- function(src, options, n) {
  dest <- figure_path(paste0(".", sub(".*[.]", "", src)), options, n)
  dir.create(dirname(dest), recursive = TRUE, showWarnings = FALSE)
  # (a program can make its files for the user's eyes only, as Octave does an
  # SVG's; a web server couldn't read a copy like that)
  file.copy(src, dest, overwrite = TRUE, copy.mode = FALSE)
  knitr::include_graphics(dest, dpi = figure_dpi(options))
}

# knitr sizes an image file by dividing its pixel width by this dpi (as 96
# pixels to the inch in HTML). Pick it so the figure comes out the size of an
# R plot with the same options: fig.width inches in LaTeX, and fig.width *
# dpi pixels in HTML, where knitr's dpi has been multiplied by fig.retina.
figure_dpi <- function(options) {
  dpi <- options$dpi %||% 72
  if (!knitr::is_html_output()) return(dpi)
  r <- options$fig.retina
  # (at fig.retina 1, an R plot has no width set, and shows at its own size)
  if (is.numeric(r) && r != 1) 96 * r else NA
}

# knitr calls this instead of the engine when a cached chunk hasn't changed,
# then reuses the saved output. Later chunks still need the chunk's effects
# on the shell (variables, cwd, ...), so run it again and drop the output.
# At cache levels 1 and 2 knitr calls the engine afterwards anyway.
cache_shell <- function(options, shell) {
  if (isTRUE(options$eval) && (!isTRUE(options$include) || options$cache == 3)) {
    res <- run_options(options, shell)
    if (!is.null(res$fig_dir)) unlink(res$fig_dir, recursive = TRUE)
  }
  invisible()
}

cache_zsh <- function(options) cache_shell(options, "zsh")
cache_bash <- function(options) cache_shell(options, "bash")
cache_fish <- function(options) cache_shell(options, "fish")
