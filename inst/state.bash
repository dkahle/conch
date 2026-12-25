# Write down what a bash session has set up, for a vhs chunk to start its
# recording from: `source state.bash FILE` in the session, or
# `bash state.bash FILE` for what a new bash has anyway.
#
# FILE gets three NUL-terminated strings for each thing: its kind, its name,
# and code that makes it again. It all runs in a subshell, so the session
# stays as it was.

(
  set +eux
  __conch_put() { builtin printf '%s\0%s\0%s\0' "$1" "$2" "$3"; }

  __conch_put program "$BASH" ''
  __conch_put dir "$PWD" ''

  builtin compgen -A variable | while IFS= builtin read -r __conch_n; do
    # (a variable that has a type but no value yet prints as an error in
    # bash 3.2)
    __conch_d=$(builtin declare -p "$__conch_n" 2>/dev/null) || builtin continue
    __conch_put variable "$__conch_n" "$__conch_d"
  done

  # the options that change what code means, not those for typing at a prompt
  for __conch_n in dotglob extglob failglob globasciiranges globskipdots \
    globstar nocaseglob nocasematch nullglob patsub_replacement xpg_echo; do
    __conch_d=$(builtin shopt -p "$__conch_n" 2>/dev/null)
    if [[ -n $__conch_d ]]; then __conch_put option "$__conch_n" "$__conch_d"; fi
  done
  for __conch_n in noclobber noglob physical pipefail; do
    if [[ -o $__conch_n ]]; then
      __conch_put option "$__conch_n" "set -o $__conch_n"
    else
      __conch_put option "$__conch_n" "set +o $__conch_n"
    fi
  done

  builtin compgen -A function | while IFS= builtin read -r __conch_n; do
    __conch_d=$(builtin declare -f "$__conch_n")
    case $(builtin declare -F | command grep -- " $__conch_n\$") in
      'declare -f'*x*' '*) __conch_d="$__conch_d"$'\n'"export -f $__conch_n" ;;
    esac
    __conch_put function "$__conch_n" "$__conch_d"
  done

  builtin compgen -A alias | while IFS= builtin read -r __conch_n; do
    __conch_put alias "$__conch_n" "$(builtin alias -- "$__conch_n")"
  done
) >"$1" 2>/dev/null || :
