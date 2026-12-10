imgcat() {
  emulate -L zsh
  local file
  if (( $# == 0 )); then
    _fleck_message 'usage: imgcat file.png [more files]'
    print -u2 -r -- "$REPLY"
    return 1
  fi
  for file in "$@"; do
    if [[ ! -r $file ]]; then
      _fleck_message 'imgcat: cannot read %s'
      builtin printf "$REPLY\n" "$file" >&2
      continue
    fi
    builtin printf '\e]1337;File=inline=1;preserveAspectRatio=1;size=%d:%s\a\n' \
      "$(/usr/bin/stat -f%z -- $file)" "$(/usr/bin/base64 < $file | /usr/bin/tr -d '\n')"
  done
}
