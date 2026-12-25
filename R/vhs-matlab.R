# Starting MATLAB where a session is, for a vhs chunk with `shell: matlab`.

# bash turns into a MATLAB that runs conch_console (in inst/matlab) before its
# first prompt. That loads what conch_save wrote down in the session, if
# there's one to copy, and clears the screen. The paths go in environment
# variables, as for start_matlab(). -nodisplay gives the same console as
# -nodesktop, but nothing it does opens a window.
matlab_start <- function(session, dir, colors = TRUE) {
  if (is_windows()) {
    stop("can't record MATLAB on Windows, where it doesn't run in a terminal", call. = FALSE)
  }
  if (is_live("matlab", session)) {
    res <- run_matlab(paste0("conch_save(", ml_quote(dir), ")"), session)
    if (res$state != "done" || res$status != 0) {
      stop("couldn't copy the MATLAB session: ", matlab_failure(res), with_output(res$output), call. = FALSE)
    }
    program <- the$matlab_programs[[session]]
  } else {
    program <- shell_path("matlab")
  }
  # conch_console should always get to clear the screen; if it can't, say so in
  # the recording and in a warning. (No backslashes: the matlab script may
  # read them its own way.)
  code <- paste(
    "try, addpath(getenv('CONCH_MATLAB')); conch_console;",
    "catch conch_error,",
    "conch_error = {conch_error.message, fopen(fullfile(getenv('CONCH_STATE'), 'problems'), 'a')};",
    "fprintf(conch_error{2}, '%s', conch_error{1}); fclose(conch_error{2});",
    "fprintf('%c[r%c[H%c[2J%c[3J%s%c', 27, 27, 27, 27, conch_error{1}, 10); clear conch_error; end"
  )
  bash_start(dir = dir, colors = colors, wait = "300s", c(
    "\\unset CONCH_WIDTH CONCH_PROMPT",
    paste0(
      "\\export CONCH_MATLAB=", sh_quote(system.file("matlab", package = "conch")),
      " CONCH_STATE=", sh_quote(dir), " CONCH_WD=", sh_quote(getwd())
    ),
    # MATLAB's greeting could scroll the line with the ^, which the tape waits
    # to see go, off a small screen. So put a ^ in the top line, and have only
    # the lines below it scroll.
    "if [[ ${size% *} -gt 3 ]]; then",
    "  \\builtin printf '\\033[H\\033[2J^\\033[2;%sr\\033[2;1H' \"${size% *}\"",
    "fi",
    paste("\\exec", sh_quote(program), "-nodisplay -nosplash -r", sh_quote(code))
  ))
}
