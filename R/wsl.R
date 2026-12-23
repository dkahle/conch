# Running a Linux program from Windows, in WSL, the Windows Subsystem for
# Linux. Macaulay2 has no Windows version, so its sessions run there.
#
# wsl.exe starts the program and passes its input and output along, in the
# Linux name of R's working directory; killing wsl.exe ends the program, and
# what it started. The rest is names: Linux sees C:/Users/me as
# /mnt/c/Users/me, or as wherever WSL's settings put it, which wslpath knows.

# Does a path name a program in WSL? One that starts with a slash does, in
# WSL's default distribution, and so does Windows's own name for a file
# there, \\wsl.localhost\Ubuntu\usr\bin\M2 (or \\wsl$\...), in that one.
in_wsl <- function(path) {
  is_windows() && grepl("^(/[^/]|//wsl([$]|[.]localhost)/[^/]+/.)", forward_slashes(path), ignore.case = TRUE)
}

# What to run to run `args` in the distribution that the path is in, after the
# program itself, when that's asked for.
wsl_command <- function(path, args = character(), run = TRUE) {
  path <- forward_slashes(path)
  distribution <- if (startsWith(path, "//")) sub("^//[^/]+/([^/]+)/.*", "\\1", path)
  c(
    unname(Sys.which("wsl")),
    if (!is.null(distribution)) c("-d", distribution),
    "--exec",
    if (run) sub("^//[^/]+/[^/]+", "", path),
    args
  )
}

# (wsl.exe's own messages are UTF-16 otherwise, which processx hangs on)
wsl_env <- function() c("current", WSL_UTF8 = "1")

# Run a command to its end. The first one to use WSL also starts it up.
wsl_run <- function(command) {
  processx::run(
    command[1], command[-1],
    env = wsl_env(), error_on_status = FALSE, timeout = 60
  )
}

# The path of a program in WSL's default distribution, or "".
wsl_which <- function(name) {
  if (!has_wsl()) return("")
  # (a login shell, for the PATH that the user's own settings make)
  command <- wsl_command("/", c("sh", "-lc", paste("command -v", name)), run = FALSE)
  res <- tryCatch(wsl_run(command), error = function(e) NULL)
  found <- if (!is.null(res)) grep("^/", split_lines(res$stdout), value = TRUE)
  if (length(found)) found[length(found)] else ""
}

# Is there a distribution? Windows comes with a wsl.exe that offers to install
# WSL, and waits for an answer, so ask the registry.
has_wsl <- function() {
  if (!is_windows() || !nzchar(Sys.which("wsl"))) return(FALSE)
  !is.null(tryCatch(
    getExportedValue("utils", "readRegistry")(
      "Software\\Microsoft\\Windows\\CurrentVersion\\Lxss", "HCU"
    )$DefaultDistribution,
    error = function(e) NULL
  ))
}

# What a program in WSL calls a file of Windows's. wslpath takes a moment, so
# keep what it says about each folder.
wsl_path <- function(path, program) {
  dir <- forward_slashes(dirname(path))
  command <- wsl_command(program, c("wslpath", "-u", dir), run = FALSE)
  key <- paste(command, collapse = "\n")
  if (is.null(the$wsl_dirs[[key]])) {
    res <- wsl_run(command)
    linux <- sub("\n$", "", res$stdout)
    if (res$status != 0 || !startsWith(linux, "/")) {
      stop("WSL can't see the folder ", dir, with_output(paste0(res$stdout, res$stderr)), call. = FALSE)
    }
    the$wsl_dirs[[key]] <- linux
  }
  paste0(sub("/$", "", the$wsl_dirs[[key]]), "/", basename(path))
}
