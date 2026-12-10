if [ -r /etc/profile ]; then . /etc/profile; fi
for _fleck_file in "$HOME/.bash_profile" "$HOME/.bash_login" "$HOME/.profile"; do
  if [ -r "$_fleck_file" ]; then
    . "$_fleck_file"
    break
  fi
done
unset _fleck_file

if [ -n "$FLECK_BIN" ]; then
  case ":$PATH:" in
    *":$FLECK_BIN:"*) ;;
    *) PATH="$PATH:$FLECK_BIN" ;;
  esac
fi

_fleck_started=
_fleck_at_prompt=0
_fleck_status=0

_fleck_preexec() {
  [ -n "$COMP_LINE" ] && return
  [ "$_fleck_at_prompt" = 1 ] || return
  if [ "$BASH_COMMAND" = '_fleck_status=$?' ]; then
    _fleck_at_prompt=0
    return
  fi
  _fleck_at_prompt=0
  _fleck_started=$SECONDS
  local text
  text=$(HISTTIMEFORMAT= builtin history 1)
  text=${text#"${text%%[![:space:]]*}"}
  text=${text#*[0-9] }
  text=${text#"${text%%[![:space:]]*}"}
  [ -n "$text" ] || text=$BASH_COMMAND
  case "$text" in
    *[[:cntrl:]]*) text=${text//[[:cntrl:]]/ } ;;
    *) builtin printf '\e]7770;command;%s\a' "${text:0:2000}" ;;
  esac
  builtin printf '\e]7770;start;%s\a\e]133;C\a' "${text:0:120}"
}

_fleck_precmd() {
  if [ -n "$_fleck_started" ]; then
    builtin printf '\e]133;D;%d\a\e]7770;end;%d;%d\a' "$_fleck_status" "$_fleck_status" "$((SECONDS - _fleck_started))"
    _fleck_started=
  fi
  local encoded=${PWD//%/%25}
  encoded=${encoded// /%20}
  builtin printf '\e]7;file://localhost%s\a' "${encoded//[[:cntrl:]]/}"
  case "$PS1" in
    *'133;A'*) ;;
    *) PS1='\[\e]133;A\a\]'"$PS1"'\[\e]133;B\a\e]7770;prompt\a\]' ;;
  esac
  _fleck_at_prompt=1
}

for _fleck_sequence in '\e[25~' '\e[29~' '\e[31~' '\e[32~' '\e[33~'; do
  bind "\"$_fleck_sequence\": \"\"" 2>/dev/null
done
unset _fleck_sequence

PROMPT_COMMAND="_fleck_status=\$?${PROMPT_COMMAND:+; $PROMPT_COMMAND}; _fleck_precmd"
trap '_fleck_preexec' DEBUG
