# What a new conch bash session runs first (after opening fd 77, its private
# copy of stdout). It's a file, not a line sent on stdin, because bash 3.2
# loses track of which file it's running after calling a function that
# came from stdin, and then names "bash" in messages, not the file.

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
