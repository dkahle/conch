# Write down what a zsh session has set up, for a vhs chunk to start its
# recording from: `source state.zsh FILE` in the session, or
# `zsh -f state.zsh FILE` for what a new zsh has anyway.
#
# FILE gets three NUL-terminated strings for each thing: its kind, its name,
# and code that makes it again. It all runs in a subshell, so the session
# stays as it was.

(
  () {
    builtin zmodload zsh/parameter
    local -A __conch_o
    __conch_o=("${(@kv)options[@]}")
    builtin emulate -L zsh
    builtin setopt no_err_exit no_err_return no_xtrace no_verbose

    print -rN -- program "$ZSH_ARGZERO" ''
    print -rN -- dir "$PWD" ''

    local __conch_n __conch_t
    for __conch_n in "${(@k)parameters}"; do
      __conch_t=$parameters[$__conch_n]
      case $__conch_t in
        (*local*|*readonly*special*|*special*readonly*) ;;
        # (zsh's own variables, such as PATH and LANG: what other programs see)
        (*special*)
          if [[ $__conch_t == scalar*export* ]]; then
            print -rN -- variable $__conch_n "export $__conch_n=${(qq)${(P)__conch_n}}"
          fi ;;
        (*) print -rN -- variable $__conch_n "$(builtin typeset -p -- $__conch_n)" ;;
      esac
    done
    print -rN -- variable fpath "fpath=(${(j: :)${(@qq)fpath}})"

    # the options that change what code means, not those for typing at a prompt
    for __conch_n in autocd autopushd bareglobqual braceccl bsdecho caseglob \
      casematch cbases clobber cshnullglob equals extendedglob glob globassign \
      globdots globstarshort globsubst ignorebraces kshglob ksharrays \
      magicequalsubst markdirs multios nomatch nullglob numericglobsort \
      octalzeroes pipefail pushdignoredups pushdsilent rcexpandparam rcquotes \
      rematchpcre shwordsplit; do
      if [[ ${__conch_o[$__conch_n]} == on ]]; then
        print -rN -- option $__conch_n "setopt $__conch_n"
      else
        print -rN -- option $__conch_n "unsetopt $__conch_n"
      fi
    done

    for __conch_n in "${(@k)functions}"; do
      print -rN -- function $__conch_n "$(builtin typeset -f -- $__conch_n)"
    done

    for __conch_n in "${(@k)aliases}"; do
      print -rN -- alias $__conch_n "$(builtin alias -L -- $__conch_n)"
    done
    for __conch_n in "${(@k)galiases}"; do
      print -rN -- alias $__conch_n "$(builtin alias -L -g -- $__conch_n)"
    done
    for __conch_n in "${(@k)saliases}"; do
      print -rN -- alias $__conch_n "$(builtin alias -L -s -- $__conch_n)"
    done
  }
) >"$1" 2>/dev/null || :
