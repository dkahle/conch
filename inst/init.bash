# What a new conch bash session runs first (after opening fd 77, its private
# copy of stdout). It's a file, not a line sent on stdin, because bash 3.2
# loses track of which file it's running after calling a function that
# came from stdin, and then names "bash" in messages, not the file.

# On Windows, put bash's own programs first on the PATH, as Git Bash does. R's
# PATH may not have them, or have Windows's own `find` and `sort` before them.
# Git for Windows keeps git and curl in another folder (ucrt64, or mingw64 in
# older versions), and MSYSTEM says which to the programs that ask.
#
# Windows doesn't set a locale either, and without one bash and its programs
# take each byte of UTF-8 text as a character. Git Bash uses the user's
# language; C.UTF-8 makes a document sort and print the same on any machine.
case $OSTYPE in
  msys* | cygwin*)
    PATH=/usr/bin:$PATH
    for __conch_d in ucrt64 mingw64 clangarm64 mingw32; do
      if [[ -x /$__conch_d/bin/git.exe ]]; then
        PATH=/$__conch_d/bin:$PATH
        export MSYSTEM="${MSYSTEM:-${__conch_d^^}}"
        break
      fi
    done
    unset __conch_d
    if [[ -z ${LC_ALL:-${LC_CTYPE:-$LANG}} ]]; then export LANG=C.UTF-8; fi
    ;;
esac

# There, conch passes a file to note bash's process group in, to kill it by.
if [[ -n $1 ]]; then builtin echo "$$" >"$1"; fi

# A session keeps aliases from chunk to chunk, so it should expand them.
shopt -s expand_aliases

# conch's marker: prints "\n<tok>:<j>:<status>:<flags>\n" to fd 77 and
# returns the status it was given, so $? carries on. Called with $_ as a
# final argument, it leaves $_ as it was, too.
__conch_mark() {
  builtin printf '\n%s:%s:%s:%s\n' "$1" "$2" "$3" "$-" >&77
  return "$3"
}
readonly -f __conch_mark
