if [[ -n ${FLECK_USER_ZDOTDIR-} ]]; then
  export ZDOTDIR=$FLECK_USER_ZDOTDIR
else
  unset ZDOTDIR
fi
unset FLECK_USER_ZDOTDIR

[[ -f ${ZDOTDIR:-$HOME}/.zshenv ]] && builtin source ${ZDOTDIR:-$HOME}/.zshenv

if [[ -o interactive && -r $FLECK_ZSH/fleck.zsh ]]; then
  _fleck_load() {
    precmd_functions=(${precmd_functions:#_fleck_load})
    builtin source $FLECK_ZSH/fleck.zsh
    unfunction _fleck_load
  }
  precmd_functions+=(_fleck_load)
  _fleck_load_before_command() {
    preexec_functions=(${preexec_functions:#_fleck_load_before_command})
    (( $+functions[_fleck_load] )) && _fleck_load
    unfunction _fleck_load_before_command
  }
  preexec_functions+=(_fleck_load_before_command)
fi
