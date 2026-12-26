# Running one chunk in RStudio. The Run button of a chunk calls its engine without rendering
# the document, and shows what comes back below the chunk. RStudio takes a list: each string in
# it shows as plain text, each file from include_graphics() as a picture, and each condition as
# an error. (Of a vector of strings, which knitr's engine_output() gives, only the first one
# shows. See runUserDefinedEngine() in RStudio's NotebookAlternateEngines.cpp.)

# RStudio sets the first option while a chunk runs. When that chunk renders a document, knitr
# has set the second. (run_chunk() takes a chunk's output in the same form.)
in_rstudio_chunk <- function() {
  (isTRUE(getOption("rstudio.notebook.executing")) || isTRUE(the$in_run_chunk)) &&
    !isTRUE(getOption("knitr.in.progress"))
}

# RStudio reads the options in `#|` lines, and takes those lines out of the code, but it leaves
# MATLAB's `%|` lines in.
rstudio_options <- function(options) {
  chunk <- knitr::partition_chunk(options$engine, as_lines(options$code))
  if (length(chunk$options)) {
    names(chunk$options) <- gsub("-", ".", names(chunk$options), fixed = TRUE)
    options[names(chunk$options)] <- chunk$options
    options$code <- chunk$code
  }
  options$echo <- FALSE
  options
}

rstudio_not_run <- function() list("(This chunk doesn't run, because of its eval option.)\n")

# The chunk's pieces of output as RStudio takes them: text (with math as its TeX code) and
# figures. `problem` is what stopped the chunk, if anything did.
rstudio_output <- function(pieces, options, problem = NULL) {
  out <- list()
  text <- ""
  for (p in c(pieces, list(NULL))) {
    if (is.character(p) && !inherits(p, "knit_image_paths")) {
      if (!identical(options$results, "hide")) text <- paste0(text, p)
      next
    }
    if (nzchar(text)) out <- c(out, sub("^\n", "", text))
    text <- ""
    if (!is.null(p)) out <- c(out, list(p))
  }
  if (is.null(problem)) return(out)
  # RStudio wouldn't show the condition with these options. A real error shows in the console
  # too. (R cuts its message off after 1000 characters, unless told otherwise.)
  if (isFALSE(options$include) || isFALSE(options$warning)) {
    old <- options(warning.length = 8170)
    on.exit(options(old))
    text <- paste(unlist(Filter(is_text, out)), collapse = "")
    stop(problem, with_output(strip_codes(text)), call. = FALSE)
  }
  c(out, list(simpleError(paste0("Error: ", problem, "\n"))))
}

# Where a chunk's figure goes: in its folder of figures, or, in RStudio, in a temporary file,
# which RStudio moves to a folder of its own.
figure_path <- function(ext, options, number = 1L) {
  if (in_rstudio_chunk()) return(temp_path("conch-figure", fileext = ext))
  knitr::fig_path(ext, options, number = number)
}
