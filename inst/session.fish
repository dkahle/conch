# What a conch fish session runs, as `fish --no-config session.fish`.
#
# fish reads all of its standard input before it runs any of it, so it can't
# take commands from conch one at a time, as bash and zsh do. This does: it
# reads a line, runs it, and waits for the next.

# conch's marker: prints "\n<tok>:<j>:<status>\n" and returns the status it
# was given, so $status carries on. (An empty fish_trace here turns off the
# traces that a chunk may have asked for.)
function __conch_mark
    set -l __conch_s $status
    set -l fish_trace
    builtin printf '\n%s:%s:%s\n' $argv[1] $argv[2] $__conch_s
    return $__conch_s
end

# fish_add_path changes fish_user_paths, and what puts that on the PATH is in
# fish's own startup file, which --no-config leaves out.
function __conch_paths --on-variable fish_user_paths
    set -l __conch_rest
    for __conch_d in $PATH
        if not contains -- $__conch_d $fish_user_paths $__conch_added
            set -a __conch_rest $__conch_d
        end
    end
    set -g __conch_added $fish_user_paths
    set -gx PATH $fish_user_paths $__conch_rest
end

function __conch_next
    set -l fish_trace
    builtin read -g __conch_line
end

while __conch_next
    eval $__conch_line
end
