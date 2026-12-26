# What the shell that bash_connect() or zsh_connect() reached runs first. conch
# sends it as text, after a line that sets $1 to the connection's token and the
# rest to the command that starts the session's own shell. It comes from bash,
# or from zsh where there's no bash. (All of it is one group, so that the shell
# has read it to the end before any of it runs.)
#
# It makes a folder for conch's files, starts the session, and passes along
# what conch sends. When that ends, because conch closed the connection or
# because it was lost, it kills the session with all it runs, which nothing
# else would do: a program that ssh started doesn't notice that ssh is gone.
{
  conch_token=$1
  shift
  conch_say() { printf '\n%s:%s:%s\n' "$conch_token" "$1" "$2"; }

  # A terminal would echo the code, and change it. (1 and 2 are for
  # connect_failure().)
  if [ -t 0 ]; then conch_say end 1; exit; fi

  for conch_dir in "${TMPDIR:-/tmp}" /tmp /var/tmp /dev/shm ''; do
    if [ -z "$conch_dir" ]; then conch_say end 2; exit; fi
    conch_dir=${conch_dir%/}/$conch_token
    if (umask 077; mkdir "$conch_dir" && mkfifo "$conch_dir/in") 2>/dev/null; then break; fi
  done

  # The session gets a process group of its own, to kill it by: bash can make
  # one with job control, and zsh needs a program for it. stderr goes where
  # stdout goes, so the two stay in order.
  exec 3<&0
  if [ -n "$BASH_VERSION" ]; then
    set -m
    BASH_ENV= "$@" <"$conch_dir/in" 2>&1 3<&- &
  elif command -v setsid >/dev/null; then
    BASH_ENV= setsid "$@" <"$conch_dir/in" 2>&1 3<&- &
  else
    BASH_ENV= "$@" <"$conch_dir/in" 2>&1 3<&- &
  fi
  conch_pid=$!
  conch_kill() { kill -KILL -- "-$conch_pid" || kill -KILL "$conch_pid"; }
  exec 2>/dev/null
  trap '' HUP PIPE
  { cat >"$conch_dir/in"; conch_kill; } <&3 >/dev/null &
  conch_cat=$!

  conch_say dir "$conch_dir"
  conch_say end 0
  wait "$conch_pid"
  conch_status=$?
  conch_kill
  rm -rf "$conch_dir"
  conch_say exit "$conch_status"
  kill -KILL -- "-$conch_cat" || kill -KILL "$conch_cat"
  exit "$conch_status"
}
