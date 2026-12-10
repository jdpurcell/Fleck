builtin source $FLECK_ZSH/../shell/localization.zsh

(( $+functions[_zsh_autosuggest_start] )) || builtin source $FLECK_ZSH/vendor/zsh-autosuggestions/zsh-autosuggestions.zsh
ZSH_AUTOSUGGEST_IGNORE_WIDGETS+=('_warp_original_*')

(( $+widgets[warp-copy] )) || builtin source $FLECK_ZSH/selection.zsh

bindkey '^[Z' redo

(( $+functions[_zsh_highlight] )) || builtin source $FLECK_ZSH/vendor/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh
typeset -gA ZSH_HIGHLIGHT_STYLES
ZSH_HIGHLIGHT_STYLES[path]=none
ZSH_HIGHLIGHT_STYLES[path_prefix]=none
ZSH_HIGHLIGHT_STYLES[autodirectory]=fg=green
ZSH_HIGHLIGHT_STYLES[precommand]=fg=green
ZSH_HIGHLIGHT_STYLES[suffix-alias]=fg=green

_fleck_report_directory() {
  emulate -L zsh
  local encoded=${PWD//\%/%25}
  encoded=${encoded// /%20}
  encoded=${encoded//$'\n'/%0A}
  builtin printf '\e]7;file://localhost%s\a' "${encoded//[[:cntrl:]]/}"
}
chpwd_functions+=(_fleck_report_directory)
_fleck_report_directory

[[ ${FLECK_PROMPT:-1} == 0 ]] || builtin source $FLECK_ZSH/prompt.zsh
[[ ${FLECK_HISTORY_SEARCH:-1} == 0 ]] || builtin source $FLECK_ZSH/history-search.zsh

[[ -z ${FLECK_BIN-} || -n ${path[(r)$FLECK_BIN]} ]] || path+=($FLECK_BIN)

builtin source $FLECK_ZSH/markers.zsh
builtin source $FLECK_ZSH/directories.zsh
builtin source $FLECK_ZSH/completion.zsh
builtin source $FLECK_ZSH/images.zsh

(( $+functions[_zsh_autosuggest_start] )) && _zsh_autosuggest_start
builtin source $FLECK_ZSH/completion-popup.zsh
