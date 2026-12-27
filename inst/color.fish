# color.sh, for fish: asks programs for color while a chunk with the `colors`
# option runs. conch sources it with `on` before the chunk, and with `off` after.
#
# fish has functions of its own for ls and grep (and some versions for diff),
# which use color in a terminal. These take their place for as long as the
# chunk runs, unless the document has defined its own.

if test "$argv[1]" = on
    for __conch_v in FORCE_COLOR CLICOLOR_FORCE NO_COLOR TERM
        if set -q $__conch_v
            set -g __conch_was_$__conch_v $$__conch_v
        end
    end
    set -gx FORCE_COLOR 1
    set -gx CLICOLOR_FORCE 1
    set -e NO_COLOR
    if contains -- "$TERM" '' dumb unknown
        set -gx TERM xterm-256color
    end
    set -g __conch_term $TERM

    # Adds the option for color, but not in a pipe or a (...), where another
    # program reads what this one prints. In a session, stdout and stderr go to
    # the same place, and a pipe or a (...) only takes stdout. (fish's own `test`
    # would see fish's stdout, not this function's.)
    function __conch_colored
        set -l fish_trace
        set -l name $argv[1]
        set -e argv[1]
        if not command test /dev/fd/1 -ef /dev/fd/2
            env -u FORCE_COLOR -u CLICOLOR_FORCE $name $argv
            return
        end
        switch $name
            case git
                command git -c color.ui=always $argv
                return
            case ls
                # (an older macOS has an ls and a diff without the option)
                command ls --color=always -d / >/dev/null 2>&1
            case diff
                command diff --color=always - - </dev/null >/dev/null 2>&1
        end
        and set -l flag --color=always
        # the document may have added --color=auto, which means no color here
        set -l given
        for arg in $argv
            if not contains -- -- $given; and contains -- $arg --color --colour --color=auto --colour=auto
                set arg --color=always
            end
            set -a given $arg
        end
        command $name $flag $given
    end

    for __conch_p in ls diff grep git
        if functions -q $__conch_p
            # (a copy doesn't say where the function came from, so `off` keeps
            # the text of what it puts back, in __conch_own_*)
            set -l __conch_own __conch_own_$__conch_p
            if not contains -- (functions --details $__conch_p) \
                    embedded:functions/$__conch_p.fish $__fish_data_dir/functions/$__conch_p.fish
                and test (functions $__conch_p | string match -v '# Defined *' | string collect) != "$$__conch_own"
                continue
            end
            functions --copy $__conch_p __conch_was_$__conch_p
            functions --erase $__conch_p
        end
        function $__conch_p --inherit-variable __conch_p
            __conch_colored $__conch_p $argv
        end
    end
else
    # Put back what the chunk left as conch had set it.
    for __conch_v in FORCE_COLOR CLICOLOR_FORCE
        if test "$$__conch_v" = 1
            set -l __conch_was __conch_was_$__conch_v
            if set -q $__conch_was
                set -gx $__conch_v $$__conch_was
            else
                set -e $__conch_v
            end
        end
    end
    if not set -q NO_COLOR; and set -q __conch_was_NO_COLOR
        set -gx NO_COLOR $__conch_was_NO_COLOR
    end
    if test "$TERM" = "$__conch_term"
        if set -q __conch_was_TERM
            set -gx TERM $__conch_was_TERM
        else
            set -e TERM
        end
    end
    for __conch_p in ls diff grep git
        if functions $__conch_p 2>/dev/null | string match -q '*__conch_colored*'
            functions --erase $__conch_p
            if functions -q __conch_was_$__conch_p
                functions --copy __conch_was_$__conch_p $__conch_p
                set -g __conch_own_$__conch_p (functions $__conch_p | string match -v '# Defined *' | string collect)
            end
        end
        functions --erase __conch_was_$__conch_p
    end
    functions --erase __conch_colored
    for __conch_v in __conch_was_{FORCE_COLOR,CLICOLOR_FORCE,NO_COLOR,TERM} __conch_term
        set -e $__conch_v
    end
end
