# conch's command splitter for fish, run as `fish --no-config split.fish FILE`,
# once `fish -n` has found that the code in FILE is whole.
#
# Prints the numbers of the lines in FILE where top-level commands start. A
# line starts one when the lines before it are whole commands, and so are it and
# the lines after it. (A line that starts with `&&` isn't, by itself.) It never
# runs the code: it only defines a function that has it as its body. And as the
# code is whole, no `end` in it can close that function early.

function whole
    set -l code (string join \n -- $argv | string collect -N)
    eval "function __conch_code
"$code"end"
end

set -l lines
while read -l line
    set -a lines $line
end <$argv[1]

echo 1
set -l i 1
while test $i -lt (count $lines)
    set -l next (math $i + 1)
    if whole $lines[1..$i]; and whole $lines[$next..-1]
        echo $next
    end
    set i $next
end
