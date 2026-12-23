# conch's command splitter for bash, run as `bash split.bash FILE`.
#
# Prints the numbers of the lines in FILE where top-level commands start,
# then "complete" unless the code ends inside an unfinished command. It never
# runs the code: after `set -n`, bash only parses. A line starts a command when
# the lines before it form whole commands; each of those checks is independent,
# so they run in parallel, each in a subshell, which nothing leaves once it has
# run `set -n`. (A new `bash -n` for each would do too, but starting one takes
# several times as long, above all on Windows.)

shopt -s extglob

# Do these lines (ending in a newline) form whole commands? (To be called in a
# subshell.)
whole() {
  # bash accepts code that ends inside a heredoc or after a backslash at the
  # end of a line, so in those cases check that the code can't take in one
  # more line: a lone ";" after it has to be a syntax error.
  case $1 in
    *'<<'* | *'\'$'\n')
      if (eval "set -n"$'\n'"$1;"$'\n') 2>/dev/null; then return 1; fi ;;
  esac
  eval "set -n"$'\n'"$1" 2>/dev/null
}

n=0
while IFS= read -r line; do
  lines[n]=$line
  n=$((n + 1))
done < "$1"

jobs=16
code=
for ((i = 0; i < n; i++)); do
  if ((i >= jobs)); then
    wait "${pids[i - jobs]}"
    ok[i - jobs]=$?
  fi
  code=$code${lines[i]}$'\n'
  whole "$code" &
  pids[i]=$!
done
for ((i = n > jobs ? n - jobs : 0; i < n; i++)); do
  wait "${pids[i]}"
  ok[i]=$?
done

echo 1
for ((i = 0; i + 1 < n; i++)); do
  if ((ok[i] == 0)); then echo $((i + 2)); fi
done
if ((ok[n - 1] == 0)); then echo complete; fi
