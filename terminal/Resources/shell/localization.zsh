# Load one catalog per shell; untranslated messages fall back to English.
typeset -gA _fleck_messages
_fleck_messages=()
typeset -g _fleck_localization_directory=${${(%):-%N}:A:h}
() {
  emulate -L zsh
  local language=${FLECK_LANGUAGE:-${LC_ALL:-${LC_MESSAGES:-${LANG:-en}}}}
  language=${(L)language}
  language=${language%%[-_.]*}
  local catalog=$_fleck_localization_directory/localizations/$language.zsh
  [[ $language == [a-z][a-z] && -r $catalog ]] && builtin source "$catalog"
  return 0
}

_fleck_message() {
  emulate -L zsh
  REPLY=${_fleck_messages[$1]:-$1}
}
