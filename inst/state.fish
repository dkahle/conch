# Write down what a fish session has set up, for a vhs chunk to start its
# recording from: `source state.fish FILE` in the session, or
# `fish --no-config state.fish FILE` for what a new fish has anyway.
#
# FILE gets three NUL-terminated strings for each thing: its kind, its name,
# and code that makes it again.

function __conch_put
    builtin printf '%s\0%s\0%s\0' $argv[1] $argv[2] "$argv[3]"
end

begin
    __conch_put program (status fish-path)
    __conch_put dir $PWD

    for __conch_n in (set --names --global)
        # (fish's own, which mostly can't be set)
        contains -- $__conch_n _ version FISH_VERSION fish_pid history hostname status pipestatus umask
        and continue
        set -l __conch_x -g
        set -qx $__conch_n; and set __conch_x -gx
        set -l __conch_v (string escape -- $$__conch_n)
        __conch_put variable $__conch_n "set $__conch_x $__conch_n $__conch_v"
    end

    # Not the ones that come with fish. But to ask about a function is to load it,
    # and many of fish's own set variables when they load. So ask about a name
    # that fish has a file for only if it's one that a document might take.
    set -l __conch_files (status list-files functions) $fish_function_path/*.fish
    set __conch_files (string replace -r '^(.*/)?(.*)\.fish$' '$2' -- $__conch_files)
    for __conch_n in (functions --all --names)
        if string match -qr '^(__|fish_)' -- $__conch_n
            and not contains -- $__conch_n fish_command_not_found fish_user_key_bindings
            and contains -- $__conch_n $__conch_files
            continue
        end
        # (An `alias` is a function that fish's own alias.fish makes, and
        # __conch_own_* is from color.fish.)
        set -l __conch_from (functions --details -- $__conch_n)
        if string match -q -- '*/alias.fish' $__conch_from; and test $__conch_n != alias
        else if contains -- "$__conch_from" n/a ''
            or string match -q -- 'embedded:*' $__conch_from
            or string match -q -- "$__fish_data_dir/*" $__conch_from
            continue
        end
        set -l __conch_v (functions -- $__conch_n | string match -v -- '# Defined *' | string collect)
        set -l __conch_own __conch_own_$__conch_n
        test "$__conch_v" = "$$__conch_own"; and continue
        __conch_put function $__conch_n $__conch_v
    end

    for __conch_n in (abbr --show)
        __conch_put alias $__conch_n $__conch_n
    end
end >$argv[1] 2>/dev/null

functions --erase __conch_put
