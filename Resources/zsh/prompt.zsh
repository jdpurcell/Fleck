zmodload zsh/datetime

typeset -g _fleck_command_started=
typeset -g _fleck_git_fd=
typeset -g _fleck_git_directory=
typeset -g _fleck_git_branch=
typeset -g _fleck_git_marks=
typeset -g _fleck_duration=
typeset -gi FLECK_SLOW_COMMAND_SECONDS=${FLECK_SLOW_COMMAND_SECONDS:-2}

_fleck_git_parse() {
  emulate -L zsh
  setopt extended_glob
  _fleck_git_branch=
  _fleck_git_marks=

  local -a status_lines
  status_lines=("${(@f)1}")
  [[ $status_lines[1] == '## '* ]] || return

  local header=${status_lines[1]#\#\# }
  local branch=${header#No commits yet on }
  branch=${branch%%...*}
  branch=${branch%% \[*}
  if [[ $branch == 'HEAD (no branch)' ]]; then
    _fleck_message 'detached HEAD'
    branch=$REPLY
  fi
  _fleck_git_branch=$branch

  local staged= modified= untracked= entry
  for entry in "${(@)status_lines[2,-1]}"; do
    if [[ $entry == '??'* ]]; then
      untracked=1
    else
      [[ ${entry[1]} != ' ' ]] && staged=1
      [[ ${entry[2]} != ' ' ]] && modified=1
    fi
  done

  local marks=
  local -a match mbegin mend
  [[ $header == (#b)*'ahead '([0-9]##)* ]] && marks+=" %F{7}↑${match[1]}%f"
  [[ $header == (#b)*'behind '([0-9]##)* ]] && marks+=" %F{7}↓${match[1]}%f"
  [[ -n $staged ]] && marks+=" %F{blue}+%f"
  [[ -n $modified ]] && marks+=" %F{yellow}●%f"
  [[ -n $untracked ]] && marks+=" %F{8}?%f"
  _fleck_git_marks=$marks
}

_fleck_git_close() {
  emulate -L zsh
  [[ -n $_fleck_git_fd ]] || return
  zle -F $_fleck_git_fd 2>/dev/null
  exec {_fleck_git_fd}<&-
  _fleck_git_fd=
}

_fleck_git_ready() {
  emulate -L zsh
  local descriptor=$1 output=
  zle -F $descriptor 2>/dev/null
  IFS= read -r -d '' -u $descriptor output
  exec {descriptor}<&-
  [[ $descriptor == $_fleck_git_fd ]] && _fleck_git_fd=
  _fleck_git_parse "$output"
  _fleck_prompt_build
  zle && zle reset-prompt -f nolast
}

_fleck_git_start() {
  emulate -L zsh
  _fleck_git_close
  if [[ $_fleck_git_directory != $PWD ]]; then
    _fleck_git_branch=
    _fleck_git_marks=
    _fleck_git_directory=$PWD
  fi
  exec {_fleck_git_fd}< <(GIT_OPTIONAL_LOCKS=0 command git status --porcelain=v1 --branch 2>/dev/null)
  zle -F $_fleck_git_fd _fleck_git_ready
}

_fleck_prompt_build() {
  emulate -L zsh
  local location=${(%):-%~}
  local parent=
  local folder=$location
  if [[ $location == */?* ]]; then
    parent=${location:h}
    [[ $parent == / ]] || parent+=/
    folder=${location:t}
  fi
  psvar=("$parent" "$folder" "$_fleck_git_branch" "$_fleck_duration")

  local divider=" %F{8}│%f "
  local newline=$'\n'
  local marker_start=$'%{\e]133;A\a%}'
  local marker_end=$'%{\e]133;B\a\e]7770;prompt\a%}'
  PROMPT="${marker_start}%F{8}╭%f %F{8}%1v%f%B%F{cyan}%2v%f%b"
  [[ -n $_fleck_git_branch ]] && PROMPT+="${divider}%F{green}%3v%f${_fleck_git_marks}"
  [[ -n $_fleck_duration ]] && PROMPT+="${divider}%F{8}%4v%f"
  PROMPT+="${newline}%F{8}╰%f %B%(?.%F{green}.%F{red})❯%f%b ${marker_end}"
  RPROMPT=
}

_fleck_prompt_preexec() {
  _fleck_command_started=$EPOCHREALTIME
}

_fleck_prompt_precmd() {
  emulate -L zsh
  _fleck_duration=
  if [[ -n $_fleck_command_started ]]; then
    local -i elapsed=$(( EPOCHREALTIME - _fleck_command_started ))
    if (( elapsed >= 3600 )); then
      _fleck_duration="$(( elapsed / 3600 ))h$(( elapsed % 3600 / 60 ))m"
    elif (( elapsed >= 60 )); then
      _fleck_duration="$(( elapsed / 60 ))m$(( elapsed % 60 ))s"
    elif (( elapsed >= FLECK_SLOW_COMMAND_SECONDS )); then
      _fleck_duration="${elapsed}s"
    fi
  fi
  _fleck_command_started=
  _fleck_git_start
  _fleck_prompt_build
}

preexec_functions+=(_fleck_prompt_preexec)
precmd_functions+=(_fleck_prompt_precmd)
_fleck_prompt_precmd
