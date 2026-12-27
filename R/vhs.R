#' The knitr engine for vhs chunks: terminal recordings
#'
#' A `vhs` chunk is a tape for [VHS](https://github.com/charmbracelet/vhs): a
#' script of what to type in a terminal, and when. conch has VHS record it, and
#' the recording becomes the chunk's figure: a video that plays when its slide
#' comes up, in a revealjs deck.
#'
#' ````
#' ```{vhs}
#' Type "git log --oneline --graph"
#' Enter
#' Sleep 3s
#' ```
#' ````
#'
#' The terminal starts as a copy of a `zsh`, `bash` or `fish` session: in its
#' folder, with its variables, functions and aliases. Nothing the tape does
#' changes the session itself. When there's no session yet, the terminal starts
#' with a new shell in the document's folder.
#'
#' The chunk option `shell` (or a `Set Shell` in the tape) can also name a
#' language, for a recording of its console. It starts as a copy of what the
#' document has set up in that language, with a warning about what it finds that
#' it can't copy:
#'
#' * `shell: R` copies the document's own R: its folder, its objects, its
#'   packages (but conch), its random seed, and the options that change how R
#'   prints numbers and fits models.
#' * `shell: python` copies the Python that the document's `python` chunks use,
#'   with reticulate: its variables, functions, classes, modules, folder,
#'   `sys.path` and random state. If there's none running, it's a new `python3`,
#'   or the one in the environment variable `RETICULATE_PYTHON`. This takes
#'   Python 3.8 or later.
#' * `shell: matlab` copies a `matlab` session: its variables, the functions and
#'   classes that chunks define, its folder, path, random state and `format`.
#'   MATLAB needs about half a minute to start for each recording, so use
#'   `cache: true`. Not on Windows.
#' * `shell: mathematica` (or `wolfram`) copies a `mathematica` session to a
#'   Wolfram kernel's text console: its folder, definitions, packages, changed
#'   options, settings and random state, with `%` as its last result. It takes a
#'   second kernel, and a license often allows only two at a time.
#' * `shell: macaulay2` (or `m2`) copies a `macaulay2` session, with its output
#'   numbers and random numbers. Macaulay2 can't save these, so the recording
#'   runs the session's code again before it starts, with all that the code
#'   does, such as writing files. To leave slow code out, give the recording a
#'   session of its own.
#'
#' Plots don't show in any of these, since a terminal would open a window for
#' one. What only works in the process that made it, such as an open file or a
#' database connection, has to be made again in the tape.
#'
#' conch picks the output file, so the tape needs no `Output` line; it leaves
#' out one for a GIF, MP4 or WebM. Any `Set` lines go at the top of the tape,
#' as always. To give every recording the same look, put `Set` lines in the
#' `conch.vhs.settings` option, for instance `options(conch.vhs.settings =
#' c('Set Theme "Dracula"', "Set FontSize 32"))`; a tape's own come after
#' them. In revealjs, recordings are 1600 by 800 pixels with a `FontSize` of
#' 38, unless you say otherwise. Everywhere else they start from VHS's own
#' settings.
#'
#' Besides the usual chunk options (`eval`, `echo`, `include`, `error`, ...),
#' these chunks understand:
#'
#' * `format`: `"mp4"`, `"webm"`, `"gif"`, or `"png"` for a still of the last
#'   screen. The default is `"mp4"` in HTML and revealjs, `"png"` in PDF, and
#'   `"gif"` in other formats, such as GitHub markdown and Word.
#' * `session`: the session to copy, `"default"` unless you say otherwise. (R
#'   and Python have only one.)
#' * `shell`: what to record, `"zsh"`, `"bash"`, `"fish"` or one of the languages
#'   above, when the tape has no `Set Shell`. The default is the shell that has a
#'   session by that name, or `"bash"` if none has, or more than one.
#' * `colors`: whether programs show colors, `TRUE` unless
#'   `options(conch.colors = FALSE)` says otherwise. In a `zsh` or `bash`
#'   recording, `ls`, `grep` and `diff` then use them too, unless the session
#'   has its own alias or function by that name. A `fish` recording gets fish's
#'   default colors for what's typed, unless the session has set its own.
#' * `autoplay`, `loop` and `controls`: how a video plays. In revealjs, it
#'   starts when its slide comes up, plays once and has no controls. In other
#'   HTML, it starts by itself, loops and has controls.
#' * `fig.cap`, `fig.alt`, `fig.align`, `out.width` and `out.height`: as for a
#'   figure. In Quarto, a chunk with a `fig-` label can be cross-referenced.
#' * `timeout`: seconds to wait for the recording. Defaults to
#'   `getOption("conch.timeout", Inf)`.
#' * `engine.path`: the vhs program. Without it, conch looks for the one that
#'   `options(conch.vhs = )` names, then for `vhs` on the `PATH`, then where
#'   Homebrew puts it.
#'
#' A tape plays in real time, so recording takes at least as long as watching.
#' Give the chunk the option `cache: true`, and knitr records it again only when
#' the tape or its options change. knitr can't tell when the session or the
#' programs in the recording change; delete the cache then, or cache the chunks
#' it needs too, and name them in the option `dependson`.
#'
#' VHS needs [ffmpeg](https://ffmpeg.org). conch never publishes a recording,
#' even if the environment variable `VHS_PUBLISH` is set.
#'
#' @param options Chunk options, from knitr.
#' @return The chunk's output, for knitr.
#' @export
eng_vhs <- function(options) {
  in_rstudio <- in_rstudio_chunk()
  if (in_rstudio) options <- rstudio_options(options)
  if (!isTRUE(options$eval)) {
    if (in_rstudio) return(rstudio_not_run())
    return(knitr::engine_output(options, options$code, ""))
  }
  lines <- as_lines(options$code)
  format <- vhs_format(options$format)
  out <- tryCatch(
    show_recording(record_tape(lines, format, options), format, options),
    error = function(e) {
      if (!isTRUE(options$error)) stop(conditionMessage(e), call. = FALSE)
      paste0("Error: ", conditionMessage(e), "\n")
    }
  )
  hidden <- identical(options$results, "hide") || identical(options$fig.show, "hide")
  pieces <- interleave(lines, 1L, "", options, function(x) if (hidden) list() else list(out))
  if (in_rstudio) return(rstudio_output(pieces, options))
  # (or Quarto would add the caption that the video already has)
  if (inherits(out, "knit_asis") && !quarto_captions(options)) options$fig.cap <- NULL
  knitr::engine_output(options, out = pieces)
}

# knitr calls this when it takes a chunk's output from its cache. That names
# the recording's file, so if someone has cleaned it away, make it again.
cache_vhs <- function(options) {
  if (!isTRUE(options$eval)) return(invisible())
  format <- vhs_format(options$format)
  if (!file.exists(recording_path(format, options))) {
    tryCatch(record_tape(as_lines(options$code), format, options), error = function(e) {
      if (!isTRUE(options$error)) stop(conditionMessage(e), call. = FALSE)
    })
  }
  invisible()
}

vhs_format <- function(format = NULL) {
  to <- knitr::pandoc_to()
  if (is.null(format)) {
    if (vhs_in_html()) return("mp4")
    still <- knitr::is_latex_output() || (!is.null(to) && to %in% c("typst", "context", "ms"))
    return(if (still) "png" else "gif")
  }
  formats <- c("mp4", "webm", "gif", "png")
  if (!is.character(format) || length(format) != 1 || !format %in% formats) {
    stop("`format` must be one of ", paste(formats, collapse = ", "), call. = FALSE)
  }
  # (RStudio can't show a video below a chunk)
  if (in_rstudio_chunk() && format != "png") return("gif")
  format
}

# HTML with a browser to play it, so not e-books or GitHub's markdown, which
# knitr counts as HTML too.
vhs_in_html <- function() {
  knitr::is_html_output(excludes = c("markdown", "gfm", "epub", "epub2"))
}

in_revealjs <- function() isTRUE(knitr::pandoc_to("revealjs"))

# Record a tape; return the file, in the chunk's figure folder.
record_tape <- function(lines, format, options) {
  path <- options$engine.path
  if (is.list(path)) path <- path[["vhs"]]
  vhs <- vhs_path(path)
  settings <- vhs_settings()
  # Check the tape by itself, so that VHS's messages count lines as the chunk
  # does.
  check_tape(vhs, settings, "`options(conch.vhs.settings)`")
  check_tape(vhs, lines, "the tape")
  tape <- split_tape(lines)
  if (!length(tape$body)) stop("the tape has nothing to record, only settings", call. = FALSE)
  late <- grep("^\\s*Set\\s+(?!TypingSpeed|Shell)", tape$body, perl = TRUE, value = TRUE)
  if (length(late)) {
    warning("VHS ignores a setting after the tape's first command: ", trimws(late[1]), call. = FALSE)
  }

  session <- options$session %||% "default"
  check_session(session)
  shell <- tape_shell(c(settings, tape$head, tape$body)) %||% options$shell %||% live_shell(session)
  dir <- tempfile("conch-vhs")
  dir.create(dir)
  on.exit(unlink(dir, recursive = TRUE), add = TRUE)
  dir <- if (is_windows()) forward_slashes(dir) else dir

  start <- shell_start(shell, session, dir, unlist(lapply(tape$body, tape_env)), records_color(options))
  if (!is.null(console_language(shell))) {
    # (VHS doesn't know these)
    tape <- lapply(tape, function(x) x[!grepl("^\\s*Set\\s+Shell\\s", x)])
    shell <- "bash"
  }
  recorded <- file.path(dir, paste0("recording.", format))
  file <- file.path(dir, "conch.tape")
  write_code(c(
    drop_settings(if (in_revealjs()) revealjs_settings, c(settings, tape$head)),
    drop_settings(settings, tape$head),
    paste("Set Shell", shell),
    tape$head,
    if (!is.null(start$file)) c(hidden_start(start$file, start$wait, start$ready, if (shell == "fish") "source" else "."), if (!starts_hidden(tape$body)) "Show"),
    tape$body,
    # (the wait gives VHS before version 2 the time to take the picture)
    if (format == "png") c(paste("Screenshot", tape_quote(recorded)), "Sleep 100ms")
  ), file)

  timeout <- options$timeout %||% getOption("conch.timeout", Inf)
  res <- run_vhs(vhs, c(if (format != "png") c("-o", recorded), file), start$env, start$path, timeout)
  if (res$timeout) stop("vhs didn't finish within ", timeout, " seconds", call. = FALSE)
  if (res$status != 0 || !file.exists(recorded)) {
    stop("vhs couldn't record the tape", with_output(vhs_messages(res)), call. = FALSE)
  }
  if (!is.null(start$problems) && file.exists(start$problems)) {
    problems <- paste(readLines(start$problems, warn = FALSE), collapse = "\n")
    warning("the recording's console isn't a full copy", with_output(problems), call. = FALSE)
  }
  dest <- recording_path(format, options)
  dir.create(dirname(dest), recursive = TRUE, showWarnings = FALSE)
  file.copy(recorded, dest, overwrite = TRUE)
  dest
}

recording_path <- function(format, options) {
  figure_path(paste0(".", format), options)
}

# ---- the vhs program ----

vhs_path <- function(path = NULL) {
  path <- path %||% getOption("conch.vhs")
  if (!is.null(path)) {
    found <- unname(Sys.which(path.expand(path)))
    if (!nzchar(found)) stop("can't find vhs at ", path, call. = FALSE)
    return(found)
  }
  # (an R started from the Dock or the Finder doesn't have Homebrew's folder
  # on its PATH)
  candidates <- c(
    unname(Sys.which("vhs")),
    "/opt/homebrew/bin/vhs", "/usr/local/bin/vhs", "/home/linuxbrew/.linuxbrew/bin/vhs"
  )
  found <- candidates[nzchar(candidates) & file.exists(candidates)]
  if (!length(found)) {
    stop(
      "can't find vhs; install it (https://github.com/charmbracelet/vhs), or set ",
      "`options(conch.vhs = )` to its path",
      call. = FALSE
    )
  }
  found[1]
}

# Run vhs. The folder it's in goes on the PATH too, last, since that's where
# Homebrew puts ffmpeg. `first` goes before everything else.
run_vhs <- function(vhs, args, env = "current", first = NULL, timeout = Inf) {
  path <- paste(c(first, Sys.getenv("PATH"), dirname(vhs)), collapse = .Platform$path.sep)
  processx::run(
    vhs, args,
    env = c(env %||% "current", PATH = path, VHS_PUBLISH = "false"),
    error_on_status = FALSE, timeout = timeout, cleanup_tree = TRUE
  )
}

check_tape <- function(vhs, lines, what) {
  if (!length(lines)) return(invisible())
  file <- temp_path("conch-check", fileext = ".tape")
  on.exit(unlink(file), add = TRUE)
  write_code(lines, file)
  res <- run_vhs(vhs, c("validate", file), timeout = 60)
  if (res$status != 0) {
    stop("vhs can't read ", what, with_output(vhs_messages(res)), call. = FALSE)
  }
}

# What vhs said went wrong: without its colors, the name of conch's file (in
# a box, on more than one line if it's long), and its progress.
vhs_messages <- function(res) {
  clean <- function(x) split_lines(gsub("\033\\[[0-9;?]*[a-zA-Z]", "", x))
  x <- clean(res$stderr)
  top <- cumsum(grepl("^[\u256d\u250c]\u2500", x))
  bottom <- cumsum(grepl("^[\u2570\u2514]\u2500", x))
  in_box <- top > c(0, bottom)[seq_along(x)]
  x <- x[!in_box & !grepl("^(File|Creating|Host your GIF)", x)]
  # (a missing ffmpeg, say, it reports on stdout)
  if (!any(nzchar(trimws(x)))) x <- clean(res$stdout)
  while (length(x) && !nzchar(trimws(x[length(x)]))) x <- x[-length(x)]
  paste(x, collapse = "\n")
}

# ---- the tape ----

# The settings at the top of a tape, and the commands after them. VHS ignores
# a setting that comes after a command, so conch's own commands have to go
# between the two. (A `Source` at the top can hold settings as well, so take
# in the lines of that tape.) conch says where the recording goes.
split_tape <- function(lines) {
  outputs <- "^\\s*Output\\s+[\"'`]?.*[.](gif|mp4|webm)[\"'`]?\\s*$"
  lines <- lines[!grepl(outputs, lines)]
  i <- 1L
  while (i <= length(lines)) {
    if (grepl("^\\s*Source\\s", lines[i])) {
      file <- unquote_tape(sub("^\\s*Source\\s+", "", lines[i]))
      inside <- readLines(file, warn = FALSE, encoding = "UTF-8")
      lines <- append(lines[-i], inside[!grepl("^\\s*Output\\s", inside)], i - 1L)
    } else if (grepl("^\\s*Set\\s+Theme\\s+\\{[^}]*$", lines[i])) {
      # a theme's JSON can go on for several lines
      while (i < length(lines) && !grepl("}", lines[i], fixed = TRUE)) i <- i + 1L
      i <- i + 1L
    } else if (grepl("^\\s*((Set|Output|Require)\\s|#|$)", lines[i])) {
      i <- i + 1L
    } else {
      break
    }
  }
  list(head = lines[seq_len(i - 1L)], body = lines[seq_along(lines) >= i])
}

# The shell that a tape's `Set Shell` names, if any. The last one counts.
tape_shell <- function(lines) {
  set <- grep("^\\s*Set\\s+Shell\\s", lines, value = TRUE)
  if (length(set)) unquote_tape(sub("^\\s*Set\\s+Shell\\s+", "", set[length(set)]))
}

# The variable that an `Env` line sets, which the tape means to have its way.
tape_env <- function(line) {
  if (grepl("^\\s*Env\\s+\\S", line)) sub("^\\s*Env\\s+[\"'`]?([^\\s\"'`]+).*", "\\1", line, perl = TRUE)
}

starts_hidden <- function(body) {
  first <- grep("^\\s*(#|$)", body, invert = TRUE, value = TRUE)[1]
  grepl("^\\s*Hide\\b", first)
}

# A string for a tape. It has no escapes, but three kinds of quotes.
tape_quote <- function(x) {
  for (q in c("\"", "`", "'")) if (!grepl(q, x, fixed = TRUE)) return(paste0(q, x, q))
  stop("a tape can't hold a string with all of \", ` and ': ", x, call. = FALSE)
}

unquote_tape <- function(x) sub("^([\"'`]?)(.*?)\\1(\\s.*)?$", "\\2", x, perl = TRUE)

# Text that reads well from the back of a room, in a video sharp enough for a
# projector. (A slide shows it at about 1000 by 500.)
revealjs_settings <- c("Set Width 1600", "Set Height 800", "Set FontSize 38")

vhs_settings <- function() {
  lines <- getOption("conch.vhs.settings")
  if (is.null(lines)) return(character())
  lines <- as_lines(lines)
  if (any(!grepl("^\\s*(Set\\s|#|$)", lines))) {
    stop("`options(conch.vhs.settings)` must hold only `Set` lines of a tape", call. = FALSE)
  }
  lines
}

# Settings without the ones that a later layer makes too. VHS takes the size as
# Width or Columns, and as Height or Rows, but not both.
drop_settings <- function(settings, later) {
  name <- function(x) {
    x <- sub("^\\s*Set\\s+(\\w+).*", "\\1", x[grepl("^\\s*Set\\s", x)])
    x[x == "Columns"] <- "Width"
    x[x == "Rows"] <- "Height"
    x
  }
  is_set <- grepl("^\\s*Set\\s", settings)
  settings[!is_set | !vapply(settings, function(s) any(name(s) %in% name(later)), NA)]
}

# ---- starting where a session is ----

# The shell with a live session by that name; bash if that doesn't settle it.
live_shell <- function(session) {
  live <- Filter(function(shell) is_live(shell, session), c("bash", "zsh", "fish"))
  if (length(live) == 1) live else "bash"
}

is_live <- function(shell, session) {
  p <- sessions[[shell]][[session]]
  !is.null(p) && p$is_alive()
}

# What it takes for VHS's shell to be a copy of the session: `file`, for it to
# source, and `path` and `env`, for vhs to find the same shell program. `skip`
# names variables to leave alone. (A console of another language comes with more;
# see bash_start().)
shell_start <- function(shell, session, dir, skip = character(), colors = TRUE) {
  language <- console_language(shell)
  if (!is.null(language)) return(console_start(language, session, dir, colors))
  if (tolower(shell) == "octave") {
    stop("conch can't record Octave sessions yet; `shell: matlab` records MATLAB", call. = FALSE)
  }
  others <- c(singular = "Singular", node = "Node", ruby = "Ruby", gap = "GAP", sage = "Sage")
  if (tolower(shell) %in% names(others)) {
    stop("conch can't record ", others[[tolower(shell)]], " sessions yet", call. = FALSE)
  }
  if (!shell %in% c("zsh", "bash", "fish")) {
    # (VHS would record an empty terminal)
    if (!nzchar(Sys.which(shell))) stop("can't find the shell ", shell, call. = FALSE)
    return(list())
  }
  if (!is.null(get_remote(shell, session))) {
    stop(sprintf(paste(
      "a recording can't show the %s session \"%s\", which runs somewhere else (see ?%s_connect);",
      "give the vhs chunk another `session`, for a terminal on this computer"
    ), shell, session, shell), call. = FALSE)
  }
  live <- is_live(shell, session)
  if (live) {
    state <- session_state(shell, session, dir)
    program <- state$program
  } else {
    program <- find_program(shell_path(shell))
  }
  file <- file.path(dir, "start")
  code <- if (live) state_code(state, shell, skip) else state_code(NULL, shell)
  # (fish's own ls, grep and diff use color in a terminal)
  aliases <- if (colors && shell != "fish") color_aliases
  write_code(c(color_variables(colors, skip, shell), code, aliases), file)
  list(file = file, path = path_to(program, shell, dir), env = shell_env(shell))
}

# A recording shows colors unless told not to, as most people's terminals do.
records_color <- function(options) {
  colors <- options$colors %||% getOption("conch.colors", TRUE)
  if (!isTRUE(colors) && !isFALSE(colors)) stop("`colors` must be TRUE or FALSE", call. = FALSE)
  colors
}

# Shell code for the variables that programs look at. (They come before the
# session's own, which win. CLICOLOR is for macOS's ls.)
color_variables <- function(colors, skip = character(), shell = "bash") {
  if (colors) {
    unset <- "NO_COLOR"
    set <- c(CLICOLOR = "1", COLORTERM = "truecolor")
  } else {
    unset <- c("CLICOLOR", "CLICOLOR_FORCE", "FORCE_COLOR", "COLORTERM")
    set <- c(NO_COLOR = "1")
  }
  unset <- setdiff(unset, skip)
  set <- set[!names(set) %in% skip]
  if (shell == "fish") {
    return(c(
      sprintf("set -e %s", unset),
      if (length(set)) sprintf("set -gx %s %s", names(set), set),
      if (colors) fish_theme
    ))
  }
  c(
    if (length(unset)) paste("\\builtin unset", paste(unset, collapse = " ")),
    if (length(set)) paste("\\builtin export", paste0(names(set), "=", set, collapse = " "))
  )
}

# VHS starts fish with --no-config, which leaves out its colors for what's typed.
# Then a suggestion looks as if it had been typed.
fish_theme <- "fish_config theme choose 'fish default' >/dev/null 2>/dev/null"

# These need an option to use colors, which a system's own startup files often
# give them. (An older macOS has an ls and a diff without it.)
color_aliases <- sprintf(
  paste(
    "\\builtin alias %1$s >/dev/null 2>&1 || \\builtin typeset -f %1$s >/dev/null 2>&1 ||",
    "! \\command %1$s --color=auto %2$s >/dev/null 2>&1 || \\builtin alias %1$s='%1$s --color=auto'"
  ),
  c("ls", "grep", "diff"), c("-d /", "x <<<x", "/dev/null /dev/null")
)

# The folder to put first on the PATH, if any, for vhs to run this program: it
# runs the first zsh or bash there.
path_to <- function(program, shell, dir) {
  if (is_windows()) return(dirname(program))
  if (program != find_program(shell)) {
    file.symlink(program, file.path(dir, shell))
    dir
  }
}

find_program <- function(path) {
  found <- unname(Sys.which(path))
  if (nzchar(found)) found else path
}

# What the session has set up that a new shell doesn't have. (The new one
# starts with R's own variables, as VHS's will.)
session_state <- function(shell, session, dir) {
  script <- system.file(paste0("state.", shell), package = "conch")
  file <- file.path(dir, "state")
  source <- if (shell == "fish") "builtin source" else "\\builtin source"
  res <- run_code(paste(source, quote_in(shell, script), quote_in(shell, file)), shell, session)
  if (res$state != "done") stop(failure(res), with_output(res$output), call. = FALSE)
  here <- read_state(file)
  program <- if (is_windows()) {
    the$groups[[shell]][[session]]$program
  } else {
    find_program(here$name[here$kind == "program"])
  }
  unlink(file)
  processx::run(
    program, c(shell_args(shell), script, file),
    env = shell_env(shell), error_on_status = FALSE, timeout = 60
  )
  new <- read_state(file)
  # (always say the PATH, as conch may put a folder first for vhs)
  same <- paste(here$kind, here$name, here$code) %in% paste(new$kind, new$name, new$code) &
    !(here$kind == "variable" & here$name == "PATH")
  list(
    program = program,
    dir = here$name[here$kind == "dir"],
    changes = here[!same & !here$kind %in% c("program", "dir"), ]
  )
}

read_state <- function(file) {
  x <- read_nul(file)
  if (!length(x) || length(x) %% 3) stop("couldn't read what the session has set up", call. = FALSE)
  m <- matrix(x, ncol = 3, byrow = TRUE)
  data.frame(kind = m[, 1], name = m[, 2], code = m[, 3])
}

# Variables that a shell or a terminal sets for itself, and prompts, which are
# VHS's to choose.
own_variables <- paste0("^(", paste(
  "_", "__conch.*", "BASH.*", "ZSH_.*", "COMP_.*", "EPOCH.*", "HIST.*", "SAVEHIST", "TTY.*",
  "PWD", "OLDPWD", "SHLVL", "PPID", "RANDOM", "SRANDOM", "SECONDS", "LINENO", "DIRSTACK",
  "PIPESTATUS", "SHELLOPTS", "FUNCNAME", "GROUPS", "OPTIND", "OPTARG", "TERM", "TERMCAP",
  "COLUMNS", "LINES", "PROCESSX_.*", "PS[0-4]", "PROMPT.*", "RPROMPT.*", "RPS[0-9]", "SPROMPT",
  "CMD_DURATION", "fish_trace", "__fish.*", "dirprev", "dirnext",
  sep = "|"
), ")$")

# The code that VHS's shell runs before the recording starts. It ends with a
# clear screen. (Options go before functions, whose code may need them, and
# aliases last, so that they change nothing here.)
state_code <- function(state, shell, skip = character()) {
  clear_screen <- if (shell == "fish") fish_clear_screen else clear_screen
  # (without a session to copy, there's only the screen to clear)
  if (is.null(state)) return(c(if (shell == "zsh") "\\builtin fc -p", clear_screen))
  x <- state$changes
  x <- x[!(x$kind == "variable" & (grepl(own_variables, x$name) | x$name %in% skip)), ]
  x <- x[!grepl("^__conch", x$name), ]
  if (shell == "fish") x <- x[!(x$kind == "function" & x$name %in% fish_prompts), ]
  c(
    if (shell == "fish") {
      paste("builtin cd", quote_in(shell, state$dir))
    } else {
      paste("\\builtin cd --", sh_quote(state$dir), ">/dev/null")
    },
    x$code[x$kind == "variable"],
    x$code[x$kind == "option"],
    x$code[x$kind == "function"],
    # (or the up arrow would bring back the line that VHS types to run this)
    if (shell == "zsh") "\\builtin fc -p",
    clear_screen,
    x$code[x$kind == "alias"]
  )
}

clear_screen <- "\\builtin printf '\\033[H\\033[2J\\033[3J'"
fish_clear_screen <- "builtin printf '\\e[H\\e[2J\\e[3J'"
fish_prompts <- c("fish_prompt", "fish_right_prompt", "fish_mode_prompt", "fish_greeting", "fish_title")

# The part of the tape that runs that code, off camera. VHS can only type, so
# wait until the line shows, press Enter, and wait until it's gone and the
# screen has a prompt, whatever that looks like. The line has a ^ in it to know
# it by.
hidden_start <- function(file, wait = NULL, ready = NULL, dot = ".") {
  c(
    "Hide",
    paste("Type@1ms", tape_quote(paste0(" ", dot, " ", sh_quote(file), " '^'"))),
    "Wait+Screen@30s /\\^/",
    "Enter",
    sprintf("Wait+Screen@%s /%s/", wait %||% "30s", ready %||% "^[^^]*[^^\\s][^^]*$"),
    "Sleep 100ms"
  )
}

# ---- consoles of other languages ----

# The languages whose console a recording can start where the document is, by
# the names that `shell` and `Set Shell` take. Each has a <language>_start() in
# a file of its own, which returns what bash_start() does.
console_names <- c(
  r = "r",
  python = "python", python3 = "python",
  matlab = "matlab",
  mathematica = "mathematica", wolfram = "mathematica",
  macaulay2 = "macaulay2", m2 = "macaulay2"
)

# The language that a `shell` names; NULL for a real shell.
console_language <- function(shell) {
  found <- unname(console_names[tolower(shell)])
  if (!is.na(found)) found
}

console_start <- function(language, session, dir, colors) {
  switch(language,
    r = r_start(dir, colors),
    python = python_start(dir, colors),
    matlab = matlab_start(session, dir, colors),
    mathematica = mathematica_start(session, dir, colors),
    macaulay2 = macaulay2_start(session, dir, colors)
  )
}

# As shell_start(), for a console: VHS has only shells, so it starts bash,
# and that runs `lines`, whose last one execs the program. CONCH_WIDTH is the
# terminal's width in columns, if it has one, and CONCH_PROMPT the escape code
# for the color of VHS's own prompts, if there are to be colors. The program
# has to clear the screen when it's ready, since that's how the tape knows. It
# can write what it couldn't copy to the file `problems`, for conch to warn
# about. If it can print more than a screenful before it's ready, `ready` is a
# pattern for the whole screen once it is.
bash_start <- function(lines, dir, colors = TRUE, wait = "120s", ready = NULL) {
  file <- file.path(dir, "start")
  write_code(c(
    "size=$(\\command stty size 2>/dev/null)",
    "\\export CONCH_WIDTH=\"${size#* }\"",
    paste0("\\export CONCH_PROMPT=", if (colors) "$'\\033[38;2;90;86;224m'"),
    color_variables(colors),
    lines
  ), file)
  bash <- find_program(shell_path("bash"))
  list(
    file = file, path = path_to(bash, "bash", dir), env = shell_env("bash"),
    problems = file.path(dir, "problems"), wait = wait, ready = ready
  )
}

# ---- the recording in the document ----

show_recording <- function(path, format, options) {
  if (format %in% c("mp4", "webm") && vhs_in_html()) return(video_output(path, options))
  knitr::include_graphics(path, dpi = NA)
}

# A video tag, as knitr and pandoc have no way to say how a video plays.
video_output <- function(path, options) {
  path <- as.character(knitr::include_graphics(path))
  slides <- in_revealjs()
  on <- function(name, default) isTRUE(options[[name]] %||% default)
  size <- function(name, value) {
    if (is.numeric(value)) value <- paste0(value, "px")
    if (length(value)) paste0(name, ": ", value[1], ";")
  }
  style <- c("max-width: 100%;", size("width", chosen_width(options)), size("height", options$out.height))
  video <- paste(c(
    "<video", sprintf("src=\"%s\"", html_escape(path)),
    # (reveal.js starts it when its slide comes up)
    if (on("autoplay", TRUE)) if (slides) "data-autoplay" else "autoplay",
    if (on("loop", !slides)) "loop",
    if (on("controls", !slides)) "controls",
    "muted playsinline",
    if (length(options$fig.alt)) sprintf("aria-label=\"%s\"", html_escape(options$fig.alt[1])),
    sprintf("style=\"%s\"", paste(style, collapse = " ")),
    options$out.extra
  ), collapse = " ")
  video <- paste0(video, "></video>")

  raw <- function(...) paste0("```{=html}\n", ..., "\n```")
  cap <- options$fig.cap[1]
  if (!length(cap) || is.na(cap) || !nzchar(cap) || quarto_captions(options)) cap <- NULL
  align <- options$fig.align
  align <- if (length(align) && align != "default") sprintf(" style=\"text-align: %s;\"", align)
  out <- if (!is.null(cap)) {
    c(
      raw("<figure class=\"figure\"", align, ">\n", video, "\n<figcaption class=\"caption figure-caption\">"),
      cap,
      raw("</figcaption>\n</figure>")
    )
  } else if (!is.null(align)) {
    raw("<div", align, ">\n", video, "\n</div>")
  } else {
    raw(video)
  }
  knitr::asis_output(paste0("\n\n", paste(out, collapse = "\n\n"), "\n\n"))
}

# Whether Quarto makes the chunk's output a numbered figure, with the caption.
quarto_captions <- function(options) {
  !is.null(knitr::opts_knit$get("quarto.version")) && grepl("^fig-", options$label)
}

# out.width, unless it's only the one that knitr gives an R plot at fig.retina
# 2, from fig.width.
chosen_width <- function(options) {
  w <- options$out.width
  r <- options$fig.retina
  if (is.numeric(w) && is.numeric(r) && isTRUE(all.equal(w[1], options$fig.width[1] * options$dpi / r))) return()
  w
}

html_escape <- function(x) {
  x <- gsub("&", "&amp;", x, fixed = TRUE)
  x <- gsub("<", "&lt;", x, fixed = TRUE)
  gsub("\"", "&quot;", x, fixed = TRUE)
}
