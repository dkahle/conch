# What bash needs on Windows. The bash that comes with Git for Windows,
# Rtools, MSYS2 or Cygwin is an ordinary bash on top of a Unix layer, which
# takes paths such as C:/Users/me as they are, so the rest of conch runs it as
# it runs any other bash. WSL's is different: it runs in a Linux virtual
# machine, with other names for Windows's files.

is_windows <- function() .Platform$OS.type == "windows"

# Where to find bash when neither engine.path nor options(conch.bash) says:
# Git for Windows, then the PATH, then Rtools. (R puts Rtools on the PATH
# itself, so Git goes first, or which bash a document gets would depend on
# whether Rtools is installed.)
windows_bash <- function(path = NULL) {
  if (!is.null(path)) {
    if (is_wsl_bash(path)) stop("conch can't use WSL's bash, ", path, "; ", bash_advice, call. = FALSE)
    found <- bash_in(path)
    return(if (nzchar(found)) found else path)
  }
  candidates <- c(git_folders(), path_bashes(), rtools_folders())
  found <- Filter(nzchar, vapply(candidates, bash_in, "", USE.NAMES = FALSE))
  if (!length(found)) stop("can't find bash; ", bash_advice, call. = FALSE)
  found[1]
}

bash_advice <- paste(
  "install Git for Windows (https://gitforwindows.org), which comes with one,",
  "or set `options(conch.bash = )` to the path of bash.exe"
)

# The bash.exe a path names: the path itself, or the one inside an install
# folder. "" if there's none. Git's bin/bash.exe only sets up the environment
# and starts usr/bin/bash.exe, so name that one instead: init.bash does the
# setting up, and killing the first wouldn't end the second.
bash_in <- function(path) {
  path <- forward_slashes(path.expand(path))
  if (!nzchar(path) || !file.exists(path)) return("")
  is_folder <- dir.exists(path)
  root <- if (is_folder) path else dirname(dirname(path))
  inside <- file.path(root, c("usr/bin/bash.exe", if (is_folder) "bin/bash.exe"))
  inside <- inside[file.exists(inside)]
  if (length(inside)) inside[1] else if (is_folder) "" else path
}

# Where Git for Windows may be: the folder that git on the PATH is in (as
# cmd/git.exe or mingw64/bin/git.exe), then the installer's own choices.
git_folders <- function(git = unname(Sys.which("git")),
                        programs = c(
                          Sys.getenv(c("ProgramFiles", "ProgramW6432"), names = FALSE),
                          file.path(Sys.getenv("LOCALAPPDATA"), "Programs")
                        )) {
  c(
    if (nzchar(git)) c(dirname(dirname(git)), dirname(dirname(dirname(git)))),
    file.path(programs, "Git")
  )
}

path_bashes <- function(path = Sys.getenv("PATH")) {
  bashes <- file.path(strsplit(path, ";", fixed = TRUE)[[1]], "bash.exe")
  bashes[!is_wsl_bash(bashes)]
}

# WSL puts its launcher in Windows's own folder, which is on every PATH.
is_wsl_bash <- function(path) {
  grepl("/(system32|sysnative|windowsapps)/+bash([.]exe)?$", forward_slashes(path), ignore.case = TRUE)
}

rtools_folders <- function(env = Sys.getenv(), folders = Sys.glob("C:/rtools*")) {
  homes <- env[grepl("^RTOOLS[0-9]+(_AARCH64)?_HOME$", names(env))]
  c(rev(unname(homes[order(names(homes))])), rev(sort(folders)))
}

# When HOME isn't set, R on Windows sets it to the Documents folder, where the
# programs bash runs, such as git and ssh, won't find their settings. Give
# bash the user's own folder then, as Git Bash does.
windows_home <- function(home = Sys.getenv("HOME"), documents = documents_folder(),
                         profile = Sys.getenv("USERPROFILE")) {
  same <- function(a, b) identical(tolower(forward_slashes(a)), tolower(forward_slashes(b)))
  if (nzchar(profile) && (!nzchar(home) || same(home, documents))) c(HOME = profile)
}

documents_folder <- function() {
  # (utils only has readRegistry() on Windows)
  tryCatch(
    getExportedValue("utils", "readRegistry")(
      "Software\\Microsoft\\Windows\\CurrentVersion\\Explorer\\Shell Folders", "HCU"
    )$Personal %||% "",
    error = function(e) ""
  )
}

# On Windows, ending a process leaves the ones it started running, and
# processx can't find them: it looks for an environment variable, which
# programs that bash starts don't pass on where it can see it. But they're all
# in bash's process group, which another bash can kill. init.bash writes the
# group's number to a file, which get_session() notes here with the bash.
kill_bash_group <- function(session) {
  group <- the$bash_groups[[session]]
  if (is.null(group)) return(invisible())
  the$bash_groups[[session]] <- NULL
  id <- if (file.exists(group$file)) readLines(group$file, warn = FALSE)
  unlink(group$file)
  if (length(id) != 1 || !grepl("^[0-9]+$", id)) return(invisible())
  try(silent = TRUE, processx::run(
    group$bash, c(shell_args("bash"), "-c", paste0("kill -KILL -- -", id)),
    env = shell_env("bash"), error_on_status = FALSE, timeout = 10
  ))
  invisible()
}
