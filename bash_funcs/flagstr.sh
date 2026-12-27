#!/bin/bash
# -*- coding: utf-8, tab-width: 2 -*-

function flagstr () {
  local FLAGS_VAR="$1"; shift
  [ -n "${FLAGS_VAR%-}" ] || FLAGS_VAR='FLAGS'
  local -n FLAGS_STR="$FLAGS_VAR"
  local FLAGS_SEP="${FLAGS_STR:0:1}"
  case "$FLAGS_SEP" in
    [A-Za-z0-9_]* | '' )
      echo E: $FUNCNAME: "Flag separator in $FLAGS_VAR" \
        'must not be a letter or digit or lowline or empty!' >&2
      return 4;;
  esac
  case "$1" in
    =some | =any | =has ) # any match = true; => all must miss for false.
      while shift && [ "$#" -ge 1 ]; do
        [ -n "$1" ] || continue
        [[ "$FLAGS_STR" == *"$FLAGS_SEP$1$FLAGS_SEP"* ]] && return 0 || true
      done
      return 1;;
    =none | =nothas ) # any match = false; => all must miss for true.
      while shift && [ "$#" -ge 1 ]; do
        [ -n "$1" ] || continue
        [[ "$FLAGS_STR" == *"$FLAGS_SEP$1$FLAGS_SEP"* ]] && return 1 || true
      done
      return 0;;
    =all ) # any miss = false; => all must match for true
      while shift && [ "$#" -ge 1 ]; do
        [ -n "$1" ] || continue
        [[ "$FLAGS_STR" == *"$FLAGS_SEP$1$FLAGS_SEP"* ]] || return 1
      done
      return 0;;
    =notall ) # any miss = true; => all must match for false
      while shift && [ "$#" -ge 1 ]; do
        [ -n "$1" ] || continue
        [[ "$FLAGS_STR" == *"$FLAGS_SEP$1$FLAGS_SEP"* ]] || return 0
      done
      return 1;;
  esac
  local FLAGS_ARG=
  # To properly remove consecutive instances of the same flag, we must first
  # double their separator so we can match them independently of each other:
  FLAGS_STR="${FLAGS_STR//"$FLAGS_SEP"/"$FLAGS_SEP$FLAGS_SEP"}"
  while [ "$#" -ge 1 ]; do
    # NB: Never return from this loop without un-doubling the separator!
    FLAGS_ARG="$1"; shift
    case "$FLAGS_ARG" in
      '' ) continue;;
      # Shorthands for shorter lines in case statements:
      '¬'--[A-Za-z0-9_]* ) FLAGS_ARG="${FLAGS_ARG#*-}";;
      --no-[A-Za-z0-9_]* ) FLAGS_ARG="${FLAGS_ARG:4}";;
      --[A-Za-z0-9_]* ) FLAGS_ARG="+${FLAGS_ARG:2}";;
    esac
    case "$FLAGS_ARG" in
      [+-][A-Za-z0-9_]* )
        # First, remove all current instances of the flag,
        # to avoid accumulating them when setting:
        FLAGS_STR="${FLAGS_STR//"$FLAGS_SEP${FLAGS_ARG:1}$FLAGS_SEP"/}"
        # Then, if we're meant to set (not delete) that flag, add it.
        # The flag string already ends with a doubled separator,
        # so we don't need one before, but two after:
        [ "${FLAGS_ARG:0:1}" == - ] || # <- either we shall delte…
          FLAGS_STR+="${FLAGS_ARG:1}$FLAGS_SEP$FLAGS_SEP" # … or we add.
        FLAGS_ARG=;;
      * ) break;; # Leaving with non-empty FLAGS_ARG means failure.
    esac
  done
  # Undo the doubling of flag separators:
  FLAGS_STR="${FLAGS_STR//"$FLAGS_SEP$FLAGS_SEP"/"$FLAGS_SEP"}"
  [ -z "$FLAGS_ARG" ] || return 4$(echo E: $FUNCNAME: >&2 \
    'Bad argument (some modifications may have been applied already):' \
    "$FLAGS_ARG" >&2)
}




return 0
