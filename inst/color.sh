# Asks programs for color while a chunk with the `colors` option runs, in code
# that bash and zsh read the same way: conch sources it with `on` before the
# chunk, and with `off` after it.
#
# Programs turn color off when they aren't writing to a terminal. Many turn it
# back on for FORCE_COLOR or CLICOLOR_FORCE (macOS's own ls is one). The
# document asks for color, so it wins over a NO_COLOR in the environment. git,
# grep, diff and GNU's ls only listen to an option, so functions add that, but
# not in a pipe or a $(...), where another program reads what they print, which
# is what they would do in a terminal. (-ef tells whether two files are the
# same one. For pipes it never says so on Windows, where /proc has their names.)

if [[ $1 == on ]]; then
  for __conch_v in FORCE_COLOR CLICOLOR_FORCE NO_COLOR TERM; do
    \builtin eval "__conch_was_$__conch_v=\"\${$__conch_v+:}\${$__conch_v-}\""
  done
  \builtin export FORCE_COLOR=1 CLICOLOR_FORCE=1
  \builtin unset NO_COLOR
  case ${TERM:-dumb} in dumb | unknown) \builtin export TERM=xterm-256color ;; esac
  __conch_term=$TERM

  # (each function runs with `set -x` off, so a trace shows what it always does)
  __conch_f='function NAME {
    { \builtin local __conch_x=$- __conch_s=0 __conch_a __conch_e=; \builtin set +x; } 2>/dev/null
    if ! { [[ /dev/fd/1 -ef /dev/fd/${__conch_fd:-77} ]] || case $OSTYPE in
      msys* | cygwin*)
        { __conch_a=$(\command readlink /proc/self/fd/9); } 9>&1 2>/dev/null
        [[ -n $__conch_a && $__conch_a == "$(\command readlink /proc/self/fd/${__conch_fd:-77} 2>/dev/null)" ]] ;;
      *) \builtin false ;;
    esac; }; then
      ( \builtin unset FORCE_COLOR CLICOLOR_FORCE; \command NAME "$@" ) || __conch_s=$?
    elif { TEST; } >/dev/null 2>&1 </dev/null; then
      # an alias may have added --color=auto, which means no color here
      case "$*" in *--colo*)
        for __conch_a; do
          \builtin shift
          case $__conch_e$__conch_a in
            --) __conch_e=end ;;
            --color | --colour | --color=auto | --colour=auto) __conch_a=--color=always ;;
          esac
          \builtin set -- "$@" "$__conch_a"
        done ;;
      esac
      \command NAME FLAG "$@" || __conch_s=$?
    else
      \command NAME "$@" || __conch_s=$?
    fi
    { case $__conch_x in *x*) \builtin set -x ;; esac; \builtin return $__conch_s; } 2>/dev/null
  }'
  # (an older macOS has an ls and a diff without the option)
  for __conch_v in "ls:--color=always:command ls --color=always -d /" \
      "diff:--color=always:command diff --color=always - -" \
      "grep:--color=always:\\builtin :" "git:-c color.ui=always:\\builtin :"; do
    if \builtin typeset -f "${__conch_v%%:*}"; then continue; fi
    __conch_g=${__conch_v#*:}
    __conch_t=${__conch_f//NAME/${__conch_v%%:*}}
    __conch_t=${__conch_t//FLAG/${__conch_g%%:*}}
    \builtin eval "${__conch_t//TEST/${__conch_g#*:}}"
  done >/dev/null
  \builtin unset __conch_v __conch_f __conch_g __conch_t
else
  # Put back what the chunk left as conch had set it.
  if [[ ${FORCE_COLOR-} == 1 ]]; then
    if [[ -n $__conch_was_FORCE_COLOR ]]; then FORCE_COLOR=${__conch_was_FORCE_COLOR#:}; else \builtin unset FORCE_COLOR; fi
  fi
  if [[ ${CLICOLOR_FORCE-} == 1 ]]; then
    if [[ -n $__conch_was_CLICOLOR_FORCE ]]; then CLICOLOR_FORCE=${__conch_was_CLICOLOR_FORCE#:}; else \builtin unset CLICOLOR_FORCE; fi
  fi
  if [[ -z ${NO_COLOR+set} && -n $__conch_was_NO_COLOR ]]; then \builtin export NO_COLOR="${__conch_was_NO_COLOR#:}"; fi
  if [[ ${TERM-} == "$__conch_term" ]]; then
    if [[ -n $__conch_was_TERM ]]; then TERM=${__conch_was_TERM#:}; else \builtin unset TERM; fi
  fi
  \builtin unset __conch_was_FORCE_COLOR __conch_was_CLICOLOR_FORCE __conch_was_NO_COLOR __conch_was_TERM __conch_term
  for __conch_v in ls diff grep git; do
    case $(\builtin typeset -f "$__conch_v") in *__conch_x*) \builtin unset -f "$__conch_v" ;; esac
  done
  \builtin unset __conch_v
fi
\builtin :
