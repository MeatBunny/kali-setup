#!/bin/bash
# Moves a capitalized home folder (from an earlier login) to its lowercase
# name, leaving a symlink so old paths still work. Never merges: if both
# exist with content, both stay for a person to sort. Arguments: the
# lowercase folder names. Prints one line per folder it touched ("moved" or
# "linked"), which the playbook reads as "changed".
set -u
for d in "$@"; do
    cap="$HOME/${d^}" low="$HOME/$d"
    # shellcheck disable=SC2015  # "skip unless a real directory", not if-then-else
    [ -d "$cap" ] && [ ! -L "$cap" ] || continue
    if [ -z "$(ls -A "$low")" ]; then
        rmdir "$low" && mv "$cap" "$low" && ln -s "$d" "$cap" && echo "moved $cap"
    elif [ -z "$(ls -A "$cap")" ]; then
        rmdir "$cap" && ln -s "$d" "$cap" && echo "linked $cap"
    else
        echo "left alone: both $cap and $low have files"
    fi
done
