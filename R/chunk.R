# Running the chunk at the editor's cursor, in Positron and RStudio. knitr finds the chunk's
# options, the engine runs it as RStudio's Run button would have it (see rstudio.R), and what
# comes back shows in the console, the Plots pane and the Viewer.

#' Run the chunk at the cursor, in Positron or RStudio
#'
#' Runs the chunk of a `.qmd` or `.Rmd` document that the cursor is in, in its
#' session in this R process, and shows its output in the console.
#' Later chunks and calls such as [zsh_run()] see its effects. Figures show in
#' the Plots pane, and recordings in the Viewer. The document needn't be saved.
#'
#' R chunks run too, in the global environment, so one key does for the whole
#' document. conch doesn't run Python and Julia chunks; the editor itself does.
#'
#' It's made for Positron, whose own "Run Cell" doesn't know most of conch's
#' languages, and sends `bash` chunks to a terminal. RStudio's Run button runs
#' conch's chunks by itself, with the output below the chunk.
#'
#' To put it on a key in Positron, choose "Preferences: Open Keyboard Shortcuts
#' (JSON)" from the Command Palette, and add this to the list, with a key that
#' you like:
#'
#' ```json
#' {
#'   "key": "cmd+alt+enter",
#'   "command": "workbench.action.executeCode.console",
#'   "when": "editorTextFocus && editorLangId == quarto",
#'   "args": { "langId": "r", "code": "conch::run_chunk()" }
#' }
#' ```
#'
#' It's also an addin, "Run conch chunk": in Positron, choose "R: Run RStudio
#' Addin" from the Command Palette, and in RStudio, use the Addins menu, where a
#' key can be set too.
#'
#' A chunk runs in the document's folder, or in knitr's `root.dir`, as in a
#' render: a session that it starts begins there, and an R chunk goes back to
#' the console's folder when it's done. Options that a setup chunk sets, with
#' `knitr::opts_chunk$set()`, count if you've run that chunk. A chunk that takes
#' its code from other chunks (`ref.label`, `<<name>>`) doesn't get it here. An
#' interrupted chunk's session ends.
#'
#' It needs the rstudioapi package, which works in both editors. The cursor has
#' to be in the text of the document, not in the visual editor.
#'
#' @return `NULL`, invisibly. A chunk that fails is an error, unless its option
#'   `error` is `TRUE`.
#' @export
#' @examples
#' \dontrun{
#' run_chunk()
#' }
run_chunk <- function() {
  doc <- editor_document()
  lines <- chunk_at(doc$lines, doc$row)
  if (is.null(lines)) stop("the cursor isn't in a chunk", call. = FALSE)
  options <- chunk_options(lines)
  engine <- knitr::knit_engines$get(options$engine)
  is_r <- tolower(options$engine) == "r"
  if (!is_r && !(is.function(engine) && identical(environment(engine), environment(eng_shell)))) {
    stop(
      "this chunk's language is ", options$engine, ", which conch doesn't run",
      if (tolower(options$engine) %in% c("python", "julia")) "; the editor itself does",
      call. = FALSE
    )
  }
  dir <- knitr::opts_knit$get("root.dir") %||% (if (nzchar(doc$path)) dirname(doc$path))
  if (!is.null(dir) && dir.exists(dir)) {
    old <- setwd(dir)
    on.exit(setwd(old))
  }
  if (is_r) return(invisible(run_r(options)))
  # (drawn for a pane of any size, so with pixels to spare)
  options$dpi <- max(options$dpi, 192)
  the$in_run_chunk <- TRUE
  on.exit(the$in_run_chunk <- FALSE, add = TRUE)
  for (piece in engine(options)) show_piece(piece)
  invisible()
}

# The document in the editor: its path ("" if it has none yet), its lines as they are now, and
# the cursor's row.
editor_document <- function() {
  if (!requireNamespace("rstudioapi", quietly = TRUE)) {
    stop("run_chunk() needs the rstudioapi package", call. = FALSE)
  }
  if (!rstudioapi::isAvailable()) {
    stop("run_chunk() runs a chunk in Positron's or RStudio's editor", call. = FALSE)
  }
  doc <- rstudioapi::getSourceEditorContext()
  if (is.null(doc) || !length(doc$selection)) {
    stop("there's no document in the editor", call. = FALSE)
  }
  list(
    path = path.expand(doc$path %||% ""), lines = as.character(doc$contents),
    row = doc$selection[[1]]$range$start[["row"]]
  )
}

# The lines of the chunk that a row is in, its first and last included, or NULL. As in knitr, a
# chunk ends at a line with as many backticks as began it, and starts in a longer fence too.
chunk_at <- function(lines, row) {
  begins <- grep(knitr::all_patterns$md$chunk.begin, lines)
  last <- 0L
  for (first in begins) {
    if (first <= last) next
    if (first > row) return(NULL)
    fence <- sub("^([\t >]*`+).*", "\\1", lines[first])
    ends <- which(sub("[ \t]+$", "", lines) == fence)
    ends <- ends[ends > first]
    last <- if (length(ends)) ends[1] else length(lines)
    if (row <= last) return(c(lines[first:last], if (!length(ends)) fence))
  }
  NULL
}

# A chunk's options as knitr has them when it runs the chunk, its code included. An option hook
# gets them, before knitr looks in the cache, and keeps knitr from running anything.
chunk_options <- function(lines) {
  options <- NULL
  hooks <- knitr::opts_hooks$get()
  on.exit(knitr::opts_hooks$restore(hooks))
  # (a chunk that fails stops a render with Quarto or R Markdown, but not with knitr alone)
  error <- knitr::opts_chunk$get("error")
  on.exit(knitr::opts_chunk$set(error = error), add = TRUE)
  knitr::opts_chunk$set(error = FALSE)
  knitr::opts_hooks$set(engine = function(o) {
    options <<- o
    o[c("engine", "eval", "cache")] <- list("asis", FALSE, 0)
    o["child"] <- list(NULL)
    o
  })
  knitr::knit(text = lines, quiet = TRUE, envir = globalenv())
  options
}

# Run an R chunk as the console would: in the global environment, one expression after the other,
# showing the values that aren't invisible. (Its plots find the Plots pane by themselves.) With
# `error: true`, it goes on after an error, as in a render.
run_r <- function(options) {
  if (isFALSE(options$eval)) return(cat(unlist(rstudio_not_run())))
  if (is.numeric(options$eval)) {
    stop(
      "run_chunk() can't run only a part of a chunk, which its eval option asks for",
      call. = FALSE
    )
  }
  # (an empty chunk's code is NULL, for which parse() would read from the console)
  exprs <- parse(text = as.character(options$code), keep.source = TRUE)
  if (identical(options$results, "hide")) {
    sink(nullfile())
    on.exit(sink())
  }
  # At the console, stop() and warning() outside of a function name no call. Here, they would
  # name the one that runs the chunk.
  this_call <- quote(eval(expr, globalenv()))
  run <- function(expr) {
    withCallingHandlers(
      {
        res <- withVisible(eval(expr, globalenv()))
        if (res$visible) print(res$value)
      },
      error = function(e) if (identical(conditionCall(e), this_call)) stop(without_call(e)),
      warning = function(w) {
        shown <- !isFALSE(options$warning)
        ours <- identical(conditionCall(w), this_call)
        if (shown && ours) warning(without_call(w))
        if (!shown || ours) invokeRestart("muffleWarning")
      },
      message = function(m) if (isFALSE(options$message)) invokeRestart("muffleMessage")
    )
  }
  for (expr in exprs) if (isTRUE(options$error)) try(run(expr)) else run(expr)
}

without_call <- function(cond) {
  cond["call"] <- list(NULL)
  cond
}

# Show a piece of a chunk's output, as rstudio_output() gives them.
show_piece <- function(x) {
  if (inherits(x, "condition")) {
    # (stop() says Error itself)
    stop(sub("^Error: ", "", trimws(conditionMessage(x))), call. = FALSE)
  }
  if (inherits(x, "knit_image_paths")) return(show_picture(as.character(x)))
  cat(x, if (!endsWith(x, "\n")) "\n", sep = "")
}

# Show a picture in the Plots pane, which keeps the earlier ones. That can't play a recording,
# so those show in the Viewer.
show_picture <- function(file) {
  on.exit(unlink(file))
  if (grepl("[.]png$", file) && requireNamespace("png", quietly = TRUE)) {
    grid::grid.newpage()
    return(grid::grid.raster(png::readPNG(file)))
  }
  page <- temp_path("conch-picture", fileext = ".html")
  writeLines(sprintf(
    "<!DOCTYPE html><title>conch</title><body style='margin:0'><img src='%s' style='max-width:100%%'>",
    knitr::image_uri(file)
  ), page)
  viewer <- getOption("viewer")
  if (is.function(viewer)) viewer(page) else cat("(The picture is in ", page, ")\n", sep = "")
}
