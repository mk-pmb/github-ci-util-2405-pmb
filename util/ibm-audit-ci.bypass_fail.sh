#!/bin/bash
# -*- coding: utf-8, tab-width: 2 -*-


function bypass_main () {
  case "$GITHUB_REPOSITORY" in
    */gha-npm-bundle ) return 0;;
  esac

  local TODAY="$(printf -- '%(%Y%m%d)T' -1)"
  [ "$TODAY" -le 2026'12'11 ] || return 2

  echo W: "Checking audit-ci bypass for $GITHUB_REPOSITORY on $TODAY." >&2
  case "$GITHUB_REPOSITORY" in
    mk-pmb/*-pmb ) ;;
    mk-pmb/*-pmb-js ) ;;
    mk-pmb/*-pmb-node ) ;;
    mk-pmb/p-tape ) ;;
    * ) return 2;;
  esac
}


bypass_main "$@"; exit $?
