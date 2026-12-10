# Capture zsh's completion candidates for the native popup. Apply a chosen
# candidate through the same completion engine rather than editing shell text.
_fleck_popup_encode() {
  REPLY=${1//\%/%25}
  REPLY=${REPLY//;/%3B}
  REPLY=${REPLY//$'\e'/%1B}
  REPLY=${REPLY//$'\a'/%07}
  REPLY=${REPLY//$'\n'/%0A}
  REPLY=${REPLY//$'\r'/%0D}
  REPLY=${REPLY//$'\t'/%09}
  REPLY=${REPLY//$'\0'/%00}
  REPLY=${REPLY//$'\u009c'/%C2%9C}
}

_fleck_popup_compadd() {
  local -a hits _fleck_popup_display_values display apre hpre asuf hsuf raw files dirs base matchers array_output ignored
  zparseopts -E P:=apre p:=hpre S:=asuf s:=hsuf Q=raw f=files /=dirs W:=base M+:=matchers \
    A:=array_output O:=array_output D:=array_output d:=display l=ignored 2>/dev/null
  # Array-only calls are completion helpers, not candidates offered to the user.
  if (( $#array_output )); then
    builtin compadd "$@"
    return $?
  fi
  if (( $#display )); then
    if [[ $display[2] == \(*\) ]]; then
      local literal=${display[2][2,-2]}
      _fleck_popup_display_values=("${(@Q)${(z)literal}}")
    else
      _fleck_popup_display_values=("${(@P)display[2]}")
    fi
  fi
  builtin compadd -A hits -D _fleck_popup_display_values "$@"
  local result=$?
  (( $#hits )) || return $result
  local hit key label directory is_directory kind detail REPLY
  local -i hit_index=0
  for hit in "$hits[@]"; do
    (( hit_index++ ))
    key=$IPREFIX${apre[2]}${hpre[2]}$hit${hsuf[2]}$ISUFFIX
    if [[ $_fleck_popup_mode == apply ]]; then
      if [[ $key == $_fleck_popup_choice ]]; then
        builtin compadd "${apre[@]}" "${hpre[@]}" "${asuf[@]}" "${hsuf[@]}" \
          "${raw[@]}" "${files[@]}" "${dirs[@]}" "${base[@]}" "${matchers[@]}" -- "$hit"
        return $?
      fi
      continue
    fi
    (( ${_fleck_popup_keys[(Ie)$key]} )) && continue
    (( $#_fleck_popup_keys < 200 )) || break
    label=${(Q)key}
    is_directory=0
    if [[ $curtag == *directories* ]] || (( $#files || $#dirs )); then
      directory=${(Q)key}
      [[ $directory == '~/'* ]] && directory=$HOME/${directory#\~/}
      if [[ ! -d $directory && -n ${base[2]} && $directory != /* ]]; then
        directory=${base[2]}/$directory
      fi
      if [[ -d $directory ]]; then
        is_directory=1
        [[ $label == */ ]] || label+=/
      fi
    fi
    if (( is_directory )); then
      kind=d
    elif (( $#files || $#dirs )); then
      kind=f
    elif [[ $hit == -* ]]; then
      kind=o
    else
      kind=c
    fi
    detail=
    if [[ $kind == (c|o) && $_fleck_popup_display_values[hit_index] == *' -- '* ]]; then
      detail=${_fleck_popup_display_values[hit_index]#* -- }
    fi
    _fleck_popup_keys+=("$key")
    _fleck_popup_labels+=("$label")
    _fleck_popup_kinds+=("$kind")
    _fleck_popup_details+=("$detail")
  done
  if [[ $_fleck_popup_mode == tab || $_fleck_popup_mode == refine ]]; then
    # Add matches normally so zsh retains its matching passes and common prefix.
    builtin compadd "$@"
    return $?
  fi
  [[ $_fleck_popup_mode == apply ]] && return 1
  return $result
}

_fleck_popup_comppost() {
  if [[ $_fleck_popup_mode == capture || $_fleck_popup_mode == refine ]]; then
    compstate[insert]=
    compstate[list]=
  elif [[ $_fleck_popup_mode == apply ]]; then
    compstate[insert]=1
    compstate[list]=
  elif (( compstate[nmatches] > 1 )); then
    compstate[list]=
  fi
}

_fleck_popup_run() {
  local saved_compadd= result
  (( $+functions[compadd] )) && saved_compadd=$functions[compadd]
  functions[compadd]=$functions[_fleck_popup_compadd]
  {
    setopt localoptions nolistbeep
    [[ $_fleck_popup_mode == tab ]] || setopt nobeep
    local -a comppostfuncs
    comppostfuncs=(_fleck_popup_comppost)
    if [[ $_fleck_popup_mode == tab ]]; then
      zle _fleck_popup_tab_complete
    else
      zle _fleck_popup_complete
    fi
    result=$?
  } always {
    if [[ -n $saved_compadd ]]; then
      functions[compadd]=$saved_compadd
    else
      unfunction compadd
    fi
  }
  return $result
}

_fleck_popup_request() {
  emulate -L zsh
  local REPLY
  _fleck_read_distance
  typeset -g _fleck_popup_id=$REPLY
  _fleck_read_distance
  local _fleck_popup_mode=capture _fleck_popup_is_refresh=0 _fleck_popup_context_valid=1
  case $REPLY in
    1) _fleck_popup_mode=tab ;;
    2) _fleck_popup_is_refresh=1 ;;
    3) _fleck_popup_is_refresh=1; _fleck_popup_mode=refine ;;
  esac
  typeset -g _fleck_popup_buffer=$BUFFER _fleck_popup_cursor=$CURSOR
  typeset -ga _fleck_popup_keys=() _fleck_popup_labels=() _fleck_popup_kinds=() _fleck_popup_details=()
  local saved_postdisplay=$POSTDISPLAY saved_mark=$MARK saved_region=$REGION_ACTIVE
  local saved_suggestion=$BUFFER$POSTDISPLAY
  {
    _fleck_popup_run
  } always {
    if [[ $_fleck_popup_mode != tab ]]; then
      BUFFER=$_fleck_popup_buffer CURSOR=$_fleck_popup_cursor
      POSTDISPLAY=$saved_postdisplay MARK=$saved_mark REGION_ACTIVE=$saved_region
    else
      if [[ $saved_suggestion == "$BUFFER"* ]]; then
        POSTDISPLAY=${saved_suggestion[$(( $#BUFFER + 1 )),-1]}
      else
        POSTDISPLAY=
      fi
      # Later popup insertion must refer to zsh's newly completed common prefix.
      _fleck_popup_buffer=$BUFFER _fleck_popup_cursor=$CURSOR
    fi
  }
  if [[ -n $POSTDISPLAY && $+widgets[autosuggest-suggest] == 1 ]]; then
    # Completion redraws clear the plugin's grey region; restore it through
    # the public widget after restoring the original suggestion text.
    zle autosuggest-suggest -f nolast -- "$BUFFER$POSTDISPLAY"
  fi
  # Publish candidates after zsh has drawn any newly inserted common prefix.
  zle -R
  if (( ! _fleck_popup_context_valid )); then
    builtin printf '\e]7770;completion-cancel;%s\a' "$_fleck_popup_id"
    return 0
  fi
  builtin printf '\e]7770;completion-begin;%s\a' "$_fleck_popup_id"
  local index label
  for (( index = 1; index <= $#_fleck_popup_keys; index++ )); do
    _fleck_popup_encode "$_fleck_popup_labels[index]"
    label=$REPLY
    _fleck_popup_encode "$_fleck_popup_details[index]"
    builtin printf '\e]7770;completion-item;%s;%s;%s;%s;%s\a' "$_fleck_popup_id" "$index" "$_fleck_popup_kinds[index]" "$label" "$REPLY"
  done
  builtin printf '\e]7770;completion-end;%s\a' "$_fleck_popup_id"
  return 0
}

_fleck_popup_apply() {
  emulate -L zsh
  local REPLY id index
  _fleck_read_distance
  id=$REPLY
  _fleck_read_distance
  index=$REPLY
  [[ $id == ${_fleck_popup_id-} && $BUFFER == $_fleck_popup_buffer && $CURSOR == $_fleck_popup_cursor ]] || return 0
  (( index >= 1 && index <= $#_fleck_popup_keys )) || return 0
  local _fleck_popup_mode=apply _fleck_popup_choice=$_fleck_popup_keys[index]
  POSTDISPLAY=
  REGION_ACTIVE=0
  _fleck_popup_run
  return 0
}

_fleck_popup_generate() {
  local -a preceding_words
  (( CURRENT > 1 )) && preceding_words=("${words[@]:0:$(( CURRENT - 1 ))}")
  local context="$CURRENT:${(j: :)${(@qqq)preceding_words}}"
  if (( ${_fleck_popup_is_refresh:-0} )); then
    if [[ $context != ${_fleck_popup_context-} ]]; then
      _fleck_popup_context_valid=0
      compstate[insert]=
      compstate[list]=
      return 1
    fi
  elif [[ $_fleck_popup_mode != apply ]]; then
    typeset -g _fleck_popup_context=$context
  fi
  # Every request needs fresh candidates, including after dismissing a popup.
  compstate[old_list]=
  compstate[old_insert]=
  [[ $_fleck_popup_mode == tab ]] && compstate[insert]=unambiguous
  _main_complete "$@"
}

zle -C _fleck_popup_complete .complete-word _fleck_popup_generate
zle -C _fleck_popup_tab_complete .expand-or-complete _fleck_popup_generate
zle -N _fleck_popup_request
zle -N _fleck_popup_apply
bindkey '^[[7777~' _fleck_popup_request
bindkey '^[[7778~' _fleck_popup_apply

_fleck_terminal_completions() {
  zle list-choices -f nolast
}
zle -N _fleck_terminal_completions
bindkey '^[[7779~' _fleck_terminal_completions
