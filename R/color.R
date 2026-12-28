# Terminal colors. A program that thinks it's writing to a terminal puts escape
# codes in its output: "\033[31m" turns the text after it red, and "\033[0m"
# turns that off again. show_codes() works out how each stretch of text should
# look, and color_blocks() writes it that way in HTML and LaTeX. Every other
# format gets the text alone.
#
# In between, the output passes through knitr, which adds comment prefixes and
# fences to it, so show_codes() hands the styles over in marks of its own:
# "\033{<style>}" before a stretch of text and "\033{}" after it, on every line.

# What the document's format can show: "html", "latex", or NULL for text only.
# (Not knitr::is_html_output(), which counts GitHub's markdown as HTML, though
# GitHub drops the colors.)
color_target <- function() {
  format <- knitr::opts_knit$get("out.format")
  if (identical(format, "latex")) return("latex")
  if (!identical(format, "markdown")) return(NULL)
  to <- sub("[-+].*", "", knitr::pandoc_to() %||% "")
  if (to %in% c("html", "html4", "html5", "revealjs", "slidy", "slideous", "dzslides", "s5")) return("html")
  if (to %in% c("latex", "beamer")) "latex"
}

# Does a chunk ask programs for color? There's no point when it can't show.
# (The option isn't called `color`, as Quarto has one of that name for dashboards
# and rejects any value but a color's name.)
asks_color <- function(options) {
  colors <- options$colors %||% getOption("conch.colors", FALSE)
  if (!isTRUE(colors) && !isFALSE(colors)) stop("`colors` must be TRUE or FALSE", call. = FALSE)
  shows <- in_rstudio_chunk() || !is.null(color_target())
  colors && shows && !identical(options$results, "asis")
}

# Every escape code but the ones for style (which end in m): strings such as
# window titles and links, "\033]...\007"; cursor movements and the like,
# "\033[2K"; and short ones, "\033(B".
other_codes <- paste0(
  "\033\\][^\007\033\n]*(?:\007|\033\\\\)?|\033[PX^_][^\033]*(?:\033\\\\)?|",
  "\033\\[[0-?]*[ -/]*[@-ln-~]|",
  "\033\\[(?:[<-?][0-?]*[ -/]*|[0-?]*[ -/]+)m|",
  "\033[ -/]+[0-~]?|\033[0-Z\\\\^-~]|\033\\[[0-?]*(?![0-?]*m)|\033(?!\\[)"
)
style_code <- "\033\\[([0-9;:]*)m"

strip_codes <- function(x) {
  has <- grepl("\033", x, fixed = TRUE)
  x[has] <- gsub(paste0(style_code, "|", other_codes), "", x[has], perl = TRUE)
  x
}

# The outputs of a chunk's commands, with their escape codes turned into marks,
# or taken out. As in a terminal, a style stays on until a code turns it off,
# in the next command's output too. Output without codes stays as it is.
show_codes <- function(outputs, options) {
  if (!any(grepl("\033", outputs, fixed = TRUE))) return(outputs)
  # (RStudio shows the codes for style itself, below a chunk as in its console)
  if (in_rstudio_chunk()) return(gsub(other_codes, "", outputs, perl = TRUE))
  if (is.null(color_target()) || identical(options$results, "asis")) return(strip_codes(outputs))
  style <- list()
  for (i in seq_along(outputs)) {
    x <- gsub(other_codes, "", outputs[i], perl = TRUE)
    m <- gregexpr(style_code, x, perl = TRUE)
    codes <- regmatches(x, m)[[1]]
    text <- regmatches(x, m, invert = TRUE)[[1]]
    marks <- character(length(text))
    marks[1] <- style_mark(style)
    for (j in seq_along(codes)) {
      style <- next_style(style, sub(style_code, "\\1", codes[j]))
      marks[j + 1] <- style_mark(style)
    }
    on <- nzchar(marks) & nzchar(text)
    for (mark in unique(marks[on])) {
      k <- on & marks == mark
      text[k] <- gsub("([^\n]+)", paste0(mark, "\\1\033{}"), text[k])
    }
    outputs[i] <- paste(text, collapse = "")
  }
  outputs
}

# A style is a list of what's on: the flags bold, faint, italic, underline,
# strike and inverse, and the colors fg and bg, as "#rrggbb". (A color a program
# picks from the terminal's own sixteen is "0" to "15" instead.)
next_style <- function(style, params) {
  if (grepl(":", params, fixed = TRUE)) {
    # "38:2::255:0:0" is another way to write "38;2;255;0;0", and "4:0" turns
    # off what "4:3" (a wavy underline) turns on
    params <- gsub("([345]8:2):[0-9]*:([0-9]+:[0-9]+:[0-9]+)", "\\1:\\2", params)
    params <- gsub("(^|;)4:0", "\\124", params)
    params <- gsub("(^|;)4:[1-9]", "\\14", params)
    params <- gsub(":", ";", params, fixed = TRUE)
  }
  p <- suppressWarnings(as.integer(strsplit(params, ";", fixed = TRUE)[[1]]))
  p[is.na(p)] <- 0L
  if (!length(p)) p <- 0L
  while (length(p)) {
    code <- p[1]
    used <- 1L
    if (code == 0) style <- list()
    else if (code %in% c(1, 2, 3, 4, 7, 9)) {
      style[[c("bold", "faint", "italic", "underline", "", "", "inverse", "", "strike")[code]]] <- TRUE
    }
    else if (code == 21) style$underline <- TRUE
    else if (code == 22) style$bold <- style$faint <- NULL
    else if (code == 23) style$italic <- NULL
    else if (code == 24) style$underline <- NULL
    else if (code == 27) style$inverse <- NULL
    else if (code == 29) style$strike <- NULL
    else if (code %in% 30:37) style$fg <- as.character(code - 30)
    else if (code %in% 90:97) style$fg <- as.character(code - 82)
    else if (code %in% 40:47) style$bg <- as.character(code - 40)
    else if (code %in% 100:107) style$bg <- as.character(code - 92)
    else if (code == 39) style$fg <- NULL
    else if (code == 49) style$bg <- NULL
    else if (code %in% c(38, 48, 58)) {
      # "5;<n>", from a table of 256, or "2;<red>;<green>;<blue>" (58 is the
      # color of the underline)
      used <- if (identical(p[2], 5L)) 3L else if (identical(p[2], 2L)) 5L else 2L
      color <- if (used > 2 && length(p) >= used && all(p[3:used] <= 255)) {
        if (used == 3) table_color(p[3]) else sprintf("#%02x%02x%02x", p[3], p[4], p[5])
      }
      if (!is.null(color) && code != 58) style[[if (code == 38) "fg" else "bg"]] <- color
    }
    p <- p[-seq_len(min(used, length(p)))]
  }
  style
}

# The table of 256: the terminal's own sixteen, a cube of colors, and grays.
table_color <- function(n) {
  if (n < 16) return(as.character(n))
  if (n > 231) return(sprintf("#%1$02x%1$02x%1$02x", as.integer(8 + 10 * (n - 232))))
  level <- c(0L, 95L, 135L, 175L, 215L, 255L)
  n <- n - 16
  sprintf("#%02x%02x%02x", level[n %/% 36 + 1], level[n %/% 6 %% 6 + 1], level[n %% 6 + 1])
}

own_sixteen <- c(
  "#000000", "#cd3131", "#0dbc79", "#e5e510", "#2472c8", "#bc3fbc", "#11a8cd", "#e5e5e5",
  "#666666", "#f14c4c", "#23d18b", "#f5f543", "#3b8eea", "#d670d6", "#29b8db", "#ffffff"
)

style_mark <- function(style) {
  if (!length(style)) return("")
  if (isTRUE(style$inverse)) {
    # (nobody knows the page's own colors, so the swap of those is white on gray)
    colors <- list(fg = style$bg, bg = style$fg %||% "#555555")
    style[c("fg", "bg")] <- NULL
    style <- c(style, colors[lengths(colors) > 0])
  }
  color <- function(x) if (nchar(x) < 3) own_sixteen[as.integer(x) + 1] else x
  parts <- intersect(c("bold", "faint", "italic", "underline", "strike"), names(style))
  if (!is.null(style$bg)) {
    # the program chose what's behind the text, so its colors are fine as they are
    bg <- color(style$bg)
    fg <- if (is.null(style$fg)) contrast(bg) else color(style$fg)
    parts <- c(parts, paste0("on=", fg, bg))
  } else if (!is.null(style$fg) && !style$fg %in% c("0", "7", "15")) {
    # (black and white are the page's own text color, whichever that is)
    parts <- c(parts, paste0("fg=", readable(color(style$fg))))
  }
  if (length(parts)) paste0("\033{", paste(parts, collapse = ","), "}") else ""
}

# How light a color is, from 0 to 1, as WCAG's contrast ratios measure it.
linear <- function(color) {
  x <- strtoi(substring(color, c(2, 4, 6), c(3, 5, 7)), 16) / 255
  ifelse(x <= 0.04045, x / 12.92, ((x + 0.055) / 1.055)^2.4)
}
lightness <- function(color) sum(c(0.2126, 0.7152, 0.0722) * linear(color))

contrast <- function(bg) if (lightness(bg) > 0.18) "#000000" else "#ffffff"

# Programs pick colors for a dark terminal, or a light one, but the page may be
# either. Text this light (0.18) has the same contrast on white as on black,
# 4.6 to 1, so give each color that lightness and keep its hue.
readable <- function(color) {
  x <- linear(color)
  y <- lightness(color)
  x <- if (y > 0.18) x * 0.18 / y else x + (1 - x) * (0.18 - y) / (1 - y)
  x <- ifelse(x <= 0.0031308, x * 12.92, 1.055 * x^(1 / 2.4) - 0.055)
  paste0("#", paste(sprintf("%02x", as.integer(round(255 * x))), collapse = ""))
}

# Write the marked output blocks in a chunk's finished text, as knitr's
# engine_output() gives it, as HTML or LaTeX. (They're verbatim blocks, which
# would show the marks as they are.)
color_blocks <- function(x) {
  has <- grepl("\033{", x, fixed = TRUE)
  x[has] <- vapply(x[has], color_block, "", USE.NAMES = FALSE)
  x
}

color_block <- function(x) {
  target <- color_target()
  fenced <- !identical(knitr::opts_knit$get("out.format"), "latex")
  lines <- strsplit(paste0(x, "\n."), "\n", fixed = TRUE)[[1]]
  opens <- grep(if (fenced) "^\\s*`{3,}" else "^\\\\begin\\{verbatim\\}$", lines)
  end <- 0L
  for (open in opens) {
    if (open <= end) next
    close <- if (fenced) sub("^(\\s*`+).*", "\\1", lines[open]) else "\\end{verbatim}"
    end <- open + match(close, lines[-seq_len(open)])
    if (is.na(end)) break
    block <- lines[seq_len(end - open - 1) + open]
    if (!any(grepl("\033{", block, fixed = TRUE))) next
    # knitr joins a chunk's blocks when `collapse` is on, going by the
    # backquotes of their fences, so this one has tildes
    fence <- if (fenced) paste0("~~~{=", target, "}")
    new <- switch(target,
      html = html_block(block, sub("^\\s*`+", "", lines[open])),
      latex = latex_block(block)
    )
    lines[seq(open, end)] <- NA
    lines[open] <- paste(c(fence, new, if (fenced) "~~~"), collapse = "\n")
  }
  x <- paste(lines[!is.na(lines)], collapse = "\n")
  # (an output hook of the document's own may have left some in something else)
  gsub("\033\\{[^}]*\\}", "", substr(x, 1, nchar(x) - 2))
}

# Lines of marked text, with each stretch of it turned into code by `text` (which
# escapes it) and `span` (which gives it a style).
style_lines <- function(lines, text, span) {
  m <- gregexpr("\033\\{[^}]*\\}", lines, perl = TRUE)
  marks <- regmatches(lines, m)
  pieces <- regmatches(lines, m, invert = TRUE)
  out <- text(unlist(pieces))
  styles <- unlist(lapply(marks, function(x) c("", substring(x, 3, nchar(x) - 1))))
  for (style in setdiff(styles, "")) {
    k <- styles == style & nzchar(out)
    parts <- strsplit(style, ",", fixed = TRUE)[[1]]
    colors <- sub(".*=", "", grep("=", parts, fixed = TRUE, value = TRUE))
    out[k] <- span(
      out[k], setdiff(parts, grep("=", parts, fixed = TRUE, value = TRUE)),
      fg = if (length(colors)) substr(colors, 1, 7),
      bg = if (length(colors) && nchar(colors) > 7) substr(colors, 8, 14)
    )
  }
  line <- rep(seq_along(lines), lengths(pieces))
  vapply(split(out, line), paste, "", collapse = "", USE.NAMES = FALSE)
}

# As pandoc writes a block, so the page's own styles for output apply. The
# styles are inline, so they need no stylesheet, and a cached chunk keeps them.
html_block <- function(lines, info) {
  # the class.output and attr.output chunk options, as in "{.a #b c="d"}" or "a"
  info <- trimws(gsub("^\\s*\\{|\\}\\s*$", "", info))
  tokens <- regmatches(info, gregexpr("[^[:space:]=]+=\"[^\"]*\"|[^[:space:]]+", info, perl = TRUE))[[1]]
  id <- startsWith(tokens, "#")
  attr <- grepl("=", tokens, fixed = TRUE)
  classes <- sub("^[.]", "", tokens[!id & !attr])
  attrs <- c(
    if (any(id)) sprintf('id="%s"', substring(tokens[id][1], 2)),
    if (length(classes)) sprintf('class="%s"', paste(classes, collapse = " ")),
    tokens[attr]
  )
  body <- style_lines(lines, html_text, html_span)
  paste0(
    "<pre", if (length(attrs)) paste0(" ", attrs, collapse = ""), "><code>",
    paste(body, collapse = "\n"), "</code></pre>"
  )
}

html_text <- function(x) {
  x <- gsub("&", "&amp;", x, fixed = TRUE)
  x <- gsub("<", "&lt;", x, fixed = TRUE)
  x <- gsub(">", "&gt;", x, fixed = TRUE)
  # (so the output can't end the fence)
  gsub("~~~", "&#126;~~", x, fixed = TRUE)
}

html_span <- function(x, flags, fg = NULL, bg = NULL) {
  css <- c(
    if ("bold" %in% flags) "font-weight:bold",
    if ("faint" %in% flags) "opacity:.75",
    if ("italic" %in% flags) "font-style:italic",
    if (any(c("underline", "strike") %in% flags)) paste0(
      "text-decoration:",
      paste(c(underline = "underline", strike = "line-through")[intersect(c("underline", "strike"), flags)], collapse = " ")
    ),
    if (!is.null(bg)) paste0("color:", fg, ";background-color:", bg),
    # a little of the page's own text color, for more contrast on any theme (a
    # browser from before 2023 takes the first color)
    if (is.null(bg) && !is.null(fg)) sprintf("color:%1$s;color:color-mix(in oklab,%1$s 75%%,currentColor)", fg)
  )
  paste0('<span style="', paste(css, collapse = ";"), '">', x, "</span>")
}

# Not a verbatim environment: Beamer only allows those on slides that pandoc
# knows have one.
latex_block <- function(lines) {
  body <- style_lines(lines, latex_text, latex_span)
  body <- paste0(ifelse(nzchar(body), "{}", "\\mbox{}"), body)
  c("\\begin{flushleft}\\ttfamily\\frenchspacing", paste(body, collapse = "\\\\\n"), "\\end{flushleft}")
}

# Escaped, with every space kept and no ligatures.
latex_text <- function(x) {
  special <- c(
    "\\" = "\\textbackslash{}", "{" = "\\{", "}" = "\\}", "$" = "\\$", "&" = "\\&",
    "%" = "\\%", "#" = "\\#", "_" = "\\_", "^" = "\\textasciicircum{}",
    "~" = "\\textasciitilde{}", "<" = "\\textless{}", ">" = "\\textgreater{}",
    "'" = "\\textquotesingle{}", "`" = "\\textasciigrave{}", "\"" = "\\char34{}",
    "-" = "-{}", "," = ",{}", "!" = "!{}", "?" = "?{}", " " = "\\ ", "\t" = "\\ \\ \\ \\ "
  )
  m <- gregexpr("[]\\\\{}$&%#_^~<>'`\",!? \t-]", x, perl = TRUE)
  regmatches(x, m) <- lapply(regmatches(x, m), function(s) unname(special[s]))
  x
}

latex_span <- function(x, flags, fg = NULL, bg = NULL) {
  rgb <- function(color) {
    paste(sprintf("%.3f", strtoi(substring(color, c(2, 4, 6), c(3, 5, 7)), 16) / 255), collapse = ",")
  }
  if (is.null(fg) && "faint" %in% flags) fg <- "#666666"
  if ("bold" %in% flags) x <- paste0("\\textbf{", x, "}")
  if ("italic" %in% flags) x <- paste0("\\textit{", x, "}")
  if ("underline" %in% flags) x <- paste0("\\underline{", x, "}")
  if (!is.null(fg)) x <- paste0("\\textcolor[rgb]{", rgb(fg), "}{", x, "}")
  if (!is.null(bg)) x <- paste0("{\\fboxsep0pt\\colorbox[rgb]{", rgb(bg), "}{\\strut{}", x, "}}")
  x
}
