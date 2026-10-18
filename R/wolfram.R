# Mathematica (Wolfram Language) sessions. The kernel isn't a shell, so these
# stand in for the shell pieces in shells.R, run.R and split.R: conch sends a
# run one line that calls run[] from inst/init.wl, and the kernel splits the
# code into expressions, evaluates them and prints conch's markers itself.
# Sessions, timeouts and read_result() are shared with the shells.

#' Run code in a persistent Mathematica session
#'
#' Sends Wolfram Language code to a long-lived kernel, so the definitions it
#' makes are still there for the next call. This is what `mathematica` chunks
#' use. Each top-level expression is evaluated in turn, as in a notebook, and
#' each result that isn't `Null` is printed; a trailing `;` hides it.
#'
#' The kernel is found from `options(conch.mathematica = )` (the kernel, or
#' the app or directory it's installed in), then the kernel WolframScript is
#' set up to use, then `WolframKernel`, `wolfram` or `math` on the `PATH`,
#' then the usual install locations, Wolfram Engine's included. It needs a
#' working license, which for a network license means the license server
#' must be reachable.
#'
#' @param code Wolfram Language code, as a string or a character vector of
#'   lines.
#' @param form How results print: `"input"` (one line of InputForm),
#'   `"output"` (the 2D OutputForm of the text kernel) or `"tex"` (TeXForm).
#'   The default comes from `getOption("conch.mathematica.form", "input")`.
#' @inheritParams zsh_run
#' @return The exit status: 0, 1 if the code has a syntax error, or 2 if its
#'   evaluation was aborted. With `intern = TRUE`, the output lines, with a
#'   `"status"` attribute when the status isn't 0.
#' @export
#' @examples
#' \dontrun{
#' mathematica_run("f[x_] := x^2")
#' mathematica_run("f[3]")
#' mathematica_run("Expand[(x + y)^3]", form = "output")
#' mathematica_restart()
#' }
mathematica_run <- function(code, session = "default", intern = FALSE,
                            timeout = getOption("conch.timeout", Inf), form = NULL) {
  res <- run_wolfram(as_lines(code), session, timeout, opts = list(form = wolfram_form(form)))
  finish_run(res, intern)
}

#' @rdname zsh_restart
#' @export
mathematica_restart <- function(session = "default") restart("mathematica", session)

#' The knitr engine for Mathematica chunks
#'
#' Loading conch makes this knitr's `mathematica` engine. Every `mathematica`
#' chunk then runs in one long-lived Wolfram kernel (see [mathematica_run()]),
#' and each expression's output appears right after its code.
#'
#' `wolfram` chunks are the same engine, under the name that Positron and
#' VS Code give the language. They share the same sessions, so what a
#' `mathematica` chunk defines, a `wolfram` chunk can use.
#'
#' Besides the options shell chunks take (`session`, `timeout`, `error`,
#' `engine.path`, see [eng_zsh()]), these chunks understand:
#'
#' * `form`: how results print, `"input"` (the default, one line of
#'   InputForm), `"output"` (2D OutputForm) or `"tex"` (typeset as display
#'   math). `options(conch.mathematica.form = )` changes the default. A
#'   result in a form wrapper (`m // MatrixForm`, `Short[...]`, `x //
#'   InputForm`) or a layout (`Grid`, `Column`, `Row`) shows the way
#'   OutputForm shows it, whatever the chunk's form. In InputForm, objects
#'   that a notebook shows as a summary box (an `InterpolatingFunction`, a
#'   `SparseArray`, a fitted model) print as their one-line summary.
#'
#' Graphics results (`Plot[...]` and friends) become figures, in the format
#' `dev` asks for (PNG, SVG, PDF or JPEG), so `fig.cap` and the other figure
#' options work as for R plots. They're `fig.width` wide, at `dpi`, and as
#' tall as the graphic's own `AspectRatio` makes them. (knitr needs the png
#' package to show a PNG at the right size when `fig.retina` isn't 1.) A list
#' of graphics makes one figure each. Any other result that holds graphics,
#' such as a `Grid` of plots or a `Manipulate` (which shows its first
#' frame), makes one figure, scaled to `fig.width`. Exporting them needs the
#' Wolfram front end, which the kernel starts the first time.
#'
#' Output follows the chunk's `comment` option in Wolfram Language's terms:
#' with a prefix set (knitr's `##`, or `#>`), each expression's output
#' becomes a `(* ... *)` comment, so the code and its output read as valid
#' Wolfram Language. With `comment: ""` (Quarto's default), output appears
#' as it is.
#'
#' A syntax error or an `Abort[]` stops the chunk, and the render unless
#' `error` is `TRUE`. Messages don't: they appear in the output, as warnings
#' do in R chunks.
#'
#' @inheritParams eng_zsh
#' @return The chunk's output, for knitr.
#' @export
eng_mathematica <- function(options) eng_shell(options, "mathematica")

#' @rdname eng_mathematica
#' @export
eng_wolfram <- function(options) eng_shell(options, "mathematica")

cache_mathematica <- function(options) cache_shell(options, "mathematica")

# Where to find a kernel when neither engine.path nor options(conch.mathematica)
# says: the kernel WolframScript is set up to use, then the PATH, then the usual
# install locations, newest version first.
wolfram_kernel <- function() {
  candidates <- c(
    wolframscript_kernels(),
    unname(Sys.which(c("WolframKernel", "wolfram", "math"))),
    mac_kernels(),
    unix_kernels()
  )
  found <- Filter(nzchar, vapply(candidates, kernel_in, "", USE.NAMES = FALSE))
  if (!length(found)) {
    stop(
      "can't find a Wolfram kernel; set `options(conch.mathematica = )` ",
      "to the path of WolframKernel",
      call. = FALSE
    )
  }
  found[1]
}

# The kernel executable a path names: the path itself, or the kernel inside an
# app bundle or install directory. "" if there's none.
kernel_in <- function(path) {
  path <- path.expand(path)
  if (!nzchar(path) || !file.exists(path)) return("")
  if (!dir.exists(path)) return(path)
  inside <- file.path(path, c(
    "WolframKernel",
    "Executables/WolframKernel",
    "Contents/MacOS/WolframKernel",
    # Wolfram Engine keeps its kernel in a Wolfram Player bundle of its own
    "Contents/Resources/Wolfram Player.app/Contents/MacOS/WolframKernel"
  ))
  inside <- inside[file.exists(inside) & !dir.exists(inside)]
  if (length(inside)) inside[1] else ""
}

# WolframScript's kernel, from its environment variable or its config file.
wolframscript_kernels <- function(env = Sys.getenv("WOLFRAMSCRIPT_KERNELPATH"),
                                  confs = c(
                                    "~/Library/Application Support/Wolfram/WolframScript/WolframScript.conf",
                                    "~/.config/Wolfram/WolframScript/WolframScript.conf"
                                  )) {
  confs <- path.expand(confs)
  lines <- unlist(lapply(confs[file.exists(confs)], readLines, warn = FALSE))
  set <- grep("^\\s*WOLFRAMSCRIPT_KERNELPATH\\s*=", lines, value = TRUE)
  paths <- gsub('^"|"$', "", trimws(sub("^[^=]*=", "", set)))
  c(env[nzchar(env)], paths)
}

# Wolfram, Mathematica and Wolfram Engine app bundles, in that order. (Wolfram
# Player has a kernel too, but it can't run arbitrary code, and WolframScript
# has none.)
mac_kernels <- function(roots = c("/Applications", "~/Applications")) {
  apps <- list.files(path.expand(roots), pattern = "(wolfram|mathematica).*[.]app$",
                     ignore.case = TRUE, full.names = TRUE)
  apps <- apps[!grepl("^wolfram ?(player|script)", basename(apps), ignore.case = TRUE)]
  apps[order(match(basename(apps), c("Wolfram.app", "Mathematica.app")), basename(apps))]
}

# Linux-style installs, <root>/<product>/<version>, newest version first.
unix_kernels <- function(roots = c("/usr/local/Wolfram", "/opt/Wolfram", "~/Wolfram")) {
  dirs <- Sys.glob(file.path(path.expand(roots), "*", "*"))
  version <- numeric_version(basename(dirs), strict = FALSE)
  dirs <- dirs[!is.na(version)]
  version <- version[!is.na(version)]
  dirs[order(version, decreasing = TRUE)]
}

wolfram_form <- function(form = NULL) {
  form <- form %||% getOption("conch.mathematica.form", "input")
  ok <- is.character(form) && length(form) == 1 && form %in% c("input", "output", "tex")
  if (!ok) stop('`form` must be "input", "output" or "tex"', call. = FALSE)
  form
}

# The figure format for knitr's `dev` option.
wolfram_dev <- function(dev) {
  dev <- tolower(as.character(dev %||% "png")[1])
  if (grepl("svg", dev)) return("svg")
  if (grepl("pdf", dev)) return("pdf")
  if (grepl("jpe?g", dev)) return("jpeg")
  "png"
}

# A Wolfram Language string literal.
# Wolfram Language has no line comments, and knitr's ## or #> would read as
# slots, so with a comment prefix set, each piece of output becomes one
# (* ... *) comment, its lines lined up under the first.
wl_commented <- function(options) {
  comment <- options$comment
  is.character(comment) && length(comment) == 1 && !is.na(comment) && nzchar(comment) &&
    !identical(options$results, "asis")
}

wl_comment <- function(x) {
  end <- if (endsWith(x, "\n")) "\n" else ""
  lines <- strsplit(sub("\n$", "", x), "\n", fixed = TRUE)[[1]]
  if (!length(lines)) return(x)
  lines <- paste0(c("(* ", rep("   ", length(lines) - 1)), lines)
  lines[length(lines)] <- paste0(lines[length(lines)], " *)")
  paste0(paste(lines, collapse = "\n"), end)
}

wl_quote <- function(x) paste0('"', gsub('(["\\\\])', "\\\\\\1", x), '"')

# A Wolfram Language association, from a list of strings, numbers and flags.
wl_assoc <- function(x) {
  x <- x[!vapply(x, is.null, TRUE)]
  vals <- vapply(x, function(v) {
    if (is.character(v)) wl_quote(v)
    else if (is.logical(v)) if (isTRUE(v)) "True" else "False"
    else format(v, scientific = FALSE)
  }, "")
  paste0("<|", paste0(wl_quote(names(x)), " -> ", vals, collapse = ", "), "|>")
}

# Run `lines` in a session. The kernel reports where each expression starts,
# and each one's output comes back separately, in `units`. With `hold`, the
# output comes back as one piece. Figure and TeX records stay in `units`, for
# the engine; `output` has them as plain text.
run_wolfram <- function(lines, session = "default", timeout = Inf, path = NULL,
                        opts = list(form = "input"), hold = FALSE) {
  p <- get_session("mathematica", session, path)
  # The file's random name doubles as the token in the markers, as for shells.
  file <- tempfile("conch", fileext = ".wl")
  on.exit(unlink(file), add = TRUE)
  tok <- sub("[.]wl$", "", basename(file))
  writeLines(enc2utf8(lines), file, useBytes = TRUE)
  opts$width <- opts$width %||% getOption("width", 80L)
  cmd <- sprintf("Conch`Private`run[%s, %s, %s];", wl_quote(file), wl_quote(tok), wl_assoc(opts))
  p$write_input(paste0(cmd, "\n"))
  res <- read_result(p, tok, timeout)
  if (res$state != "done") forget_session("mathematica", session)

  out <- res$output
  starts <- 1L
  m <- regexpr(paste0("\n", tok, ":starts:[0-9,]*\n"), out)
  if (m != -1) {
    found <- sub(".*:starts:", "", trimws(regmatches(out, m)))
    starts <- suppressWarnings(as.integer(strsplit(found, ",", fixed = TRUE)[[1]]))
    regmatches(out, m) <- ""
  }
  if (!length(starts) || anyNA(starts)) starts <- 1L
  units <- split_units(out, tok, length(starts))
  units$outputs <- wolfram_tidy(units$outputs)
  # A run that reached the last marker reports 0; one that stopped early (a
  # syntax error, an abort) reports run[]'s status.
  if (res$state == "done" && units$done == length(starts)) res$status <- 0L
  if (hold) {
    units$done <- as.integer(units$done == length(starts))
    units$outputs <- paste(units$outputs, collapse = "")
    starts <- 1L
  }
  res$output <- wolfram_text(paste(units$outputs, collapse = ""), tok)
  res$units <- units$outputs
  res$done <- units$done
  res$lines <- lines
  res$starts <- starts
  res$timeout <- timeout
  res$shell <- "mathematica"
  res$tok <- tok
  res$fig_dir <- opts$figures
  res
}

# What a chunk asks of the kernel: the result form, and where and how to
# export figures.
wolfram_opts <- function(options) {
  dir <- tempfile("conch-figs")
  dir.create(dir)
  list(
    form = wolfram_form(options$form),
    figures = dir,
    dev = wolfram_dev(options$dev),
    fig.width = options$fig.width %||% 7,
    dpi = options$dpi %||% 72
  )
}

# The kernel starts each message on a new line of its own, leaving a blank
# line above it whenever the output before it ended its line, which is
# nearly always. Drop that line.
wolfram_tidy <- function(x) {
  gsub("(^|\n)\n(?=[[:alpha:]$][[:alnum:]$`]*::[[:alnum:]$]+: )", "\\1", x, perl = TRUE)
}

wolfram_rx <- function(tok, kind = "fig|tex") paste0("\n", tok, ":(", kind, "):([^\n]*)\n")

# Output with conch's records turned back into text: TeX as it is, figures
# (which only a chunk asks for) dropped.
wolfram_text <- function(x, tok) {
  x <- gsub(wolfram_rx(tok, "tex"), "\\2\n", x)
  gsub(wolfram_rx(tok, "fig"), "", x)
}

# A function that turns one expression's output into the pieces knitr's
# engine_output() takes: text, figures (moved to the chunk's figure path) and
# display math.
wolfram_pieces <- function(res, options) {
  n <- 0L
  function(x) {
    m <- gregexpr(wolfram_rx(res$tok), x, perl = TRUE)[[1]]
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

place_figure <- function(src, options, n) {
  dest <- knitr::fig_path(paste0(".", sub(".*[.]", "", src)), options, number = n)
  dir.create(dirname(dest), recursive = TRUE, showWarnings = FALSE)
  file.copy(src, dest, overwrite = TRUE)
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
