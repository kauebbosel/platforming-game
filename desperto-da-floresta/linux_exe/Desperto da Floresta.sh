#!/bin/sh
printf '\033c\033]0;%s\a' Desperto da Floresta
base_path="$(dirname "$(realpath "$0")")"
"$base_path/Desperto da Floresta.x86_64" "$@"
