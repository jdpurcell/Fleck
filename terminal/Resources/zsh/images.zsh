imgcat() {
  emulate -L zsh
  local file
  if (( $# == 0 )); then
    if [[ ${FLECK_LANGUAGE:-en} == es ]]; then
      print -u2 "uso: imgcat archivo.png [más archivos]"
    else
      print -u2 "usage: imgcat file.png [more files]"
    fi
    return 1
  fi
  for file in "$@"; do
    if [[ ! -r $file ]]; then
      if [[ ${FLECK_LANGUAGE:-en} == es ]]; then
        print -u2 "imgcat: no se puede leer $file"
      else
        print -u2 "imgcat: cannot read $file"
      fi
      continue
    fi
    builtin printf '\e]1337;File=inline=1;preserveAspectRatio=1;size=%d:%s\a\n' \
      "$(/usr/bin/stat -f%z -- $file)" "$(/usr/bin/base64 < $file | /usr/bin/tr -d '\n')"
  done
}
