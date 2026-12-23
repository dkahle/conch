# What bash and zsh need on Windows. The bash that comes with Git for Windows,
# Rtools, MSYS2 or Cygwin is an ordinary bash on top of a Unix layer, which
# takes paths such as C:/Users/me as they are, so the rest of conch runs it as
# it runs any other bash; so is MSYS2's or Cygwin's zsh. WSL's bash is
# different: it runs in a Linux virtual machine, with other names for
# Windows's files.

is_windows <- function() .Platform$OS.type == "windows"

# Where to find bash when neither engine.path nor options(conch.bash) says:
# Git for Windows, then the PATH, then Rtools. (R puts Rtools on the PATH
# itself, so Git goes first, or which bash a document gets would depend on
# whether Rtools is installed.)
windows_bash <- function(path = NULL) {
  if (!is.null(path)) {
    if (is_wsl_bash(path)) stop("conch can't use WSL's bash, ", path, "; ", bash_advice, call. = FALSE)
    found <- shell_in(path, "bash")
    return(if (nzchar(found)) found else path)
  }
  first_shell(c(git_folders(), path_bashes(), rtools_folders()), "bash", bash_advice)
}

# Where to find zsh: the PATH, then MSYS2, which is where to get one, then the
# other Unix layers, where people add it.
windows_zsh <- function(path = NULL, on_path = unname(Sys.which("zsh"))) {
  if (!is.null(path)) {
    found <- shell_in(path, "zsh")
    return(if (nzchar(found)) found else path)
  }
  first_shell(
    c(on_path, "C:/msys64", git_folders(), rtools_folders(), "C:/cygwin64"), "zsh",
    paste(
      "install MSYS2 (https://www.msys2.org) and run `pacman -S zsh` in it,",
      "or set `options(conch.zsh = )` to the path of zsh.exe"
    )
  )
}

bash_advice <- paste(
  "install Git for Windows (https://gitforwindows.org), which comes with one,",
  "or set `options(conch.bash = )` to the path of bash.exe"
)

first_shell <- function(candidates, shell, advice) {
  found <- Filter(nzchar, vapply(candidates, shell_in, "", shell = shell, USE.NAMES = FALSE))
  if (!length(found)) stop("can't find ", shell, "; ", advice, call. = FALSE)
  found[1]
}

# The bash.exe or zsh.exe a path names: the path itself, or the one inside an
# install folder. "" if there's none. Git's bin/bash.exe only sets up the
# environment and starts usr/bin/bash.exe, so name that one instead:
# windows.sh does the setting up, and killing the first wouldn't end the
# second.
shell_in <- function(path, shell) {
  path <- forward_slashes(path.expand(path))
  if (!nzchar(path) || !file.exists(path)) return("")
  is_folder <- dir.exists(path)
  root <- if (is_folder) path else dirname(dirname(path))
  inside <- file.path(root, c("usr/bin", if (is_folder) "bin"), paste0(shell, ".exe"))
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
# programs a shell runs, such as git and ssh, won't find their settings. Give
# the shell the user's own folder then, as Git Bash does.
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

# path.expand(), but where "~" can also be the user's own folder on Windows,
# not only Documents: programs such as elan put their files there.
expand_home <- function(path, profile = Sys.getenv("USERPROFILE")) {
  expanded <- path.expand(path)
  if (!is_windows() || !nzchar(profile) || file.exists(expanded)) return(expanded)
  sub("^~(?=/|$)", forward_slashes(profile), forward_slashes(path), perl = TRUE)
}

# The file name of a program.
exe <- function(name) if (is_windows()) paste0(name, ".exe") else name

# On Windows, ending a process leaves the ones it started running, and
# processx can't find them: it looks for an environment variable, which
# programs that a shell starts don't pass on where it can see it. But they're
# all in the shell's process group, which another shell can kill. windows.sh
# writes the group's number to a file, which get_session() notes here with
# the shell. A program that's only just starting can miss the signal, and the
# group can look empty meanwhile, so the other shell repeats it until it has
# found nothing five times in a row, for a few seconds at most.
kill_group <- function(shell, session) {
  group <- the$groups[[shell]][[session]]
  if (is.null(group)) return(invisible())
  the$groups[[shell]][[session]] <- NULL
  id <- if (file.exists(group$file)) readLines(group$file, warn = FALSE)
  unlink(group$file)
  if (length(id) != 1 || !grepl("^[0-9]+$", id)) return(invisible())
  code <- sprintf(paste(
    "i=0 none=0; while (( none < 5 && i++ < 30 )); do",
    "if kill -KILL -- -%s 2>/dev/null; then none=0; else (( ++none )); fi;",
    "/bin/sleep 0.1; done"
  ), id)
  # (a busy Windows can take a while to start the shell)
  try(silent = TRUE, processx::run(
    group$program, c(shell_args(shell), "-c", code),
    env = shell_env(shell), error_on_status = FALSE, timeout = 60
  ))
  invisible()
}
