# Render combining accents with their base character instead of as <hex> text.
setopt combiningchars

_warp_selection_bounds() {
  selection_start=$(( MARK < CURSOR ? MARK : CURSOR ))
  selection_end=$(( MARK < CURSOR ? CURSOR : MARK ))
}

# Keep an editing selection through redraw-only widgets, but reject a stale
# region if another widget changes the input, caret, mark, or history entry.
typeset -g _warp_selection_state=

_warp_remember_selection() {
  _warp_selection_state=$HISTNO:$MARK:$CURSOR:$PREBUFFER$BUFFER
}

_warp_selection_is_current() {
  (( REGION_ACTIVE )) && [[ $_warp_selection_state == $HISTNO:$MARK:$CURSOR:$PREBUFFER$BUFFER ]]
}

_warp_start_selection() {
  (( REGION_ACTIVE )) && return
  MARK=$CURSOR
  REGION_ACTIVE=1
}

_warp_delete_selection() {
  local selection_start selection_end
  _warp_selection_bounds
  BUFFER=${BUFFER[1,selection_start]}${BUFFER[selection_end+1,-1]}
  CURSOR=$selection_start
  REGION_ACTIVE=0
  _warp_selection_state=
}

_warp_copy_selection() {
  local selection_start selection_end
  _warp_selection_bounds
  (( selection_end > selection_start )) || return
  print -rn -- "${BUFFER[selection_start+1,selection_end]}" | pbcopy
}

warp-select-left-char() { _warp_start_selection; zle .backward-char; _warp_remember_selection }
warp-select-right-char() { _warp_start_selection; zle .forward-char; _warp_remember_selection }
warp-select-left-word() { _warp_start_selection; zle .backward-word; _warp_remember_selection }
warp-select-right-word() { _warp_start_selection; zle .emacs-forward-word; _warp_remember_selection }
warp-select-to-line-start() { _warp_start_selection; zle .beginning-of-line; _warp_remember_selection }
warp-select-to-line-end() { _warp_start_selection; zle .end-of-line; _warp_remember_selection }

warp-select-mouse() {
  emulate -L zsh
  local REPLY first last
  _brisa_read_distance
  first=$REPLY
  _brisa_read_distance
  last=$REPLY
  REGION_ACTIVE=0
  (( first != last )) || return 0
  if [[ -n $PREBUFFER ]]; then
    # Bring previously accepted continuation lines back into the editable buffer.
    typeset -g _brisa_pending_mouse_selection=$'\e[7773~'"$first;$last;"
    zle .push-line-or-edit
    return 0
  fi
  # Clamp to actual input, excluding blank cells and autosuggestions.
  [[ $PREBUFFER$BUFFER != *$'\t'* || ${_brisa_input_supported-0} == 1 ]] || return 0
  (( first = first < $#BUFFER ? first : $#BUFFER ))
  (( last = last < $#BUFFER ? last : $#BUFFER ))
  (( first != last )) || return 0
  MARK=$first
  CURSOR=$last
  REGION_ACTIVE=1
  _warp_remember_selection
  builtin printf '\e]7770;selection\a'
}

warp-select-mouse-extend() {
  emulate -L zsh
  local REPLY anchor
  _brisa_read_distance
  [[ $PREBUFFER$BUFFER != *$'\t'* || ${_brisa_input_supported-0} == 1 ]] || return 0
  (( anchor = REGION_ACTIVE ? MARK : CURSOR ))
  if [[ -n $PREBUFFER ]]; then
    (( anchor += $#PREBUFFER ))
    if (( anchor == REPLY )); then
      (( CURSOR = anchor - $#PREBUFFER ))
      REGION_ACTIVE=0
      return 0
    fi
    typeset -g _brisa_pending_mouse_selection=$'\e[7773~'"$anchor;$REPLY;"
    zle .push-line-or-edit
    return 0
  fi
  MARK=$anchor
  (( CURSOR = REPLY < $#BUFFER ? REPLY : $#BUFFER ))
  (( REGION_ACTIVE = CURSOR != MARK ))
  _warp_remember_selection
  builtin printf '\e]7770;selection\a'
}

warp-move-mouse() {
  emulate -L zsh
  local REPLY
  _brisa_read_distance
  [[ $PREBUFFER$BUFFER != *$'\t'* || ${_brisa_input_supported-0} == 1 ]] || return 0
  REGION_ACTIVE=0
  if (( REPLY < $#PREBUFFER )); then
    typeset -g _brisa_pending_mouse_selection=$'\e[7776~'"$REPLY;"
    zle .push-line-or-edit
    return 0
  fi
  (( REPLY -= $#PREBUFFER ))
  (( CURSOR = REPLY < $#BUFFER ? REPLY : $#BUFFER ))
  return 0
}

warp-select-mouse-all() {
  emulate -L zsh
  local length=$(( $#PREBUFFER + $#BUFFER ))
  if [[ -n $PREBUFFER ]]; then
    typeset -g _brisa_pending_mouse_selection=$'\e[7773~0;'"$length;"
    zle .push-line-or-edit
    return 0
  fi
  MARK=0
  CURSOR=$length
  (( REGION_ACTIVE = length > 0 ))
  _warp_remember_selection
  builtin printf '\e]7770;selection\a'
}

_brisa_resume_mouse_selection() {
  [[ -n ${_brisa_pending_mouse_selection-} ]] || return 0
  zle -U "$_brisa_pending_mouse_selection"
  unset _brisa_pending_mouse_selection
}

_brisa_report_input() {
  emulate -L zsh
  local input=$PREBUFFER$BUFFER payload
  [[ ${+_brisa_reported_input} == 1 && ${_brisa_reported_input-} == $input ]] && return 0
  typeset -g _brisa_reported_input=$input
  typeset -g _brisa_input_supported=0
  # Bound metadata for large pastes; keep control characters out of the OSC payload.
  if (( $#input > 16384 )); then
    builtin printf '\e]7770;input-invalid\a'
    return 0
  fi
  payload=${input//\%/%25}
  payload=${payload//$'\a'/%07}
  payload=${payload//$'\e'/%1B}
  payload=${payload//$'\n'/%0A}
  payload=${payload//$'\r'/%0D}
  payload=${payload//$'\t'/%09}
  payload=${payload//$'\0'/%00}
  payload=${payload//$'\u009c'/%C2%9C}
  # Match the app's byte limit, including the "input;" prefix.
  local LC_ALL=C
  if (( $#payload > 65530 )); then
    builtin printf '\e]7770;input-invalid\a'
    return 0
  fi
  _brisa_input_supported=1
  builtin printf '\e]7770;input;%s\a' "$payload"
}

# push-line-or-edit restarts ZLE, so queue the range in the new editing session.
autoload -Uz add-zle-hook-widget
add-zle-hook-widget line-init _brisa_resume_mouse_selection
add-zle-hook-widget line-pre-redraw _brisa_report_input

warp-copy() {
  (( REGION_ACTIVE )) || return 0
  _warp_copy_selection
}

warp-cut() {
  (( REGION_ACTIVE )) || return 0
  _warp_copy_selection
  _warp_delete_selection
}

warp-backward-char() {
  if (( REGION_ACTIVE )); then
    CURSOR=$(( MARK < CURSOR ? MARK : CURSOR ))
    REGION_ACTIVE=0
  else
    zle .backward-char
  fi
}

warp-forward-char() {
  if (( REGION_ACTIVE )); then
    CURSOR=$(( MARK > CURSOR ? MARK : CURSOR ))
    REGION_ACTIVE=0
  else
    zle .forward-char
  fi
}

for selection_widget in warp-select-left-char warp-select-right-char warp-select-left-word \
  warp-select-right-word warp-select-to-line-start warp-select-to-line-end warp-select-mouse warp-select-mouse-extend warp-select-mouse-all warp-move-mouse warp-copy warp-cut; do
  zle -N $selection_widget
done

zle -N backward-char warp-backward-char
zle -N forward-char warp-forward-char

for movement_widget in backward-word forward-word beginning-of-line end-of-line; do
  functions[_warp_deselect_$movement_widget]="REGION_ACTIVE=0; zle .$movement_widget -- \"\$@\""
  zle -N $movement_widget _warp_deselect_$movement_widget
done

for replacing_widget in self-insert bracketed-paste; do
  zle -A $replacing_widget _warp_original_$replacing_widget
  functions[_warp_replace_$replacing_widget]="if _warp_selection_is_current; then _warp_delete_selection; else REGION_ACTIVE=0; fi; zle _warp_original_$replacing_widget -- \"\$@\""
  zle -N $replacing_widget _warp_replace_$replacing_widget
done

for deleting_widget in backward-delete-char delete-char; do
  zle -A $deleting_widget _warp_original_$deleting_widget
  functions[_warp_delete_$deleting_widget]="if _warp_selection_is_current; then _warp_delete_selection; else REGION_ACTIVE=0; zle _warp_original_$deleting_widget -- \"\$@\"; fi"
  zle -N $deleting_widget _warp_delete_$deleting_widget
done

unset selection_widget movement_widget replacing_widget deleting_widget

zle_highlight+=(region:bg=8,fg=15)

bindkey '^[[1;2D' warp-select-left-char
bindkey '^[[1;2C' warp-select-right-char
bindkey '^[[29~' warp-select-left-word
bindkey '^[[31~' warp-select-right-word
bindkey '^[[32~' warp-select-to-line-start
bindkey '^[[25~' warp-select-to-line-end
bindkey '^[[33~' warp-copy
bindkey '^X^W' warp-cut
bindkey '^[[7773~' warp-select-mouse
bindkey '^[[7774~' warp-select-mouse-extend
bindkey '^[[7775~' warp-select-mouse-all
bindkey '^[[7776~' warp-move-mouse
