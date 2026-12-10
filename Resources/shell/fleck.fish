if set -q FLECK_BIN; and not contains -- $FLECK_BIN $PATH
    set -gx PATH $PATH $FLECK_BIN
end

function _fleck_preexec --on-event fish_preexec
    set -g _fleck_started (date +%s)
    set -l text (string join ' ' -- $argv)
    if not string match -rq '[[:cntrl:]]' -- "$text"
        printf '\e]7770;command;%s\a' (string sub -l 2000 -- "$text")
    end
    set text (string replace -ra '[[:cntrl:]]' ' ' -- "$text")
    printf '\e]7770;start;%s\a\e]133;C\a' (string sub -l 120 -- "$text")
end

function _fleck_postexec --on-event fish_postexec
    set -l code $status
    if set -q _fleck_started
        printf '\e]133;D;%d\a\e]7770;end;%d;%d\a' $code $code (math (date +%s) - $_fleck_started)
        set -e _fleck_started
    end
end

function _fleck_prompt --on-event fish_prompt
    set -l encoded (string replace -a '%' '%25' -- $PWD | string replace -a ' ' '%20')
    printf '\e]7;file://localhost%s\a' "$encoded"
    printf '\e]133;A\a\e]7770;prompt\a'
end

for _fleck_sequence in \e\[25~ \e\[29~ \e\[31~ \e\[32~ \e\[33~
    bind $_fleck_sequence ''
end
set -e _fleck_sequence
