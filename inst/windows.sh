# What a new conch bash or zsh session runs first on Windows, in code that both
# shells read the same way.

# Put the shell's own programs first on the PATH, as Git Bash does. R's PATH
# may not have them, or have Windows's own `find` and `sort` before them. Or it
# has the ones of another Unix layer, such as Rtools's, which don't see the
# variables this shell exports. Git for Windows keeps git and curl in another
# folder (ucrt64, or mingw64 in older versions), and MSYSTEM says which to the
# programs that ask.
#
# Windows doesn't set a locale either, and without one the shell's programs
# take each byte of UTF-8 text as a character. Git Bash uses the user's
# language; C.UTF-8 makes a document sort and print the same on any machine.
case $OSTYPE in
  msys* | cygwin*)
    PATH=/usr/bin:$PATH
    for __conch_d in ucrt64:UCRT64 mingw64:MINGW64 clangarm64:CLANGARM64 mingw32:MINGW32; do
      if [[ -x /${__conch_d%:*}/bin/git.exe ]]; then
        PATH=/${__conch_d%:*}/bin:$PATH
        export MSYSTEM="${MSYSTEM:-${__conch_d#*:}}"
        break
      fi
    done
    unset __conch_d
    if [[ -z ${LC_ALL:-${LC_CTYPE:-$LANG}} ]]; then export LANG=C.UTF-8; fi
    ;;
esac

# conch passes a file to note the shell's process group in, to kill it by.
builtin echo "$$" >"$1"
