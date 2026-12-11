#!/bin/bash
# -*- coding: utf-8, tab-width: 2 -*-


function adjust_eslint_version () {
  export LANG{,UAGE}=en_US.UTF-8  # make error messages search engine-friendly
  set -o errexit -o pipefail
  trap 'echo T: "Failed at $BASH_SOURCE line $LINENO: $BASH_COMMAND" >&2' ERR

  [ "$WANT_NODEJS_VERSION" != 0 ] || return 0
  [ -f package.json ] || return 0

  echo D: $FUNCNAME: "Reading $PWD/package.json."
  local ALL_DEPS='to_entries[] | select(.key | endswith("ependencies"))'$(
    )' | .value | keys[]'
  ALL_DEPS="$(<package.json jq --raw-output "$ALL_DEPS")"
  ALL_DEPS=" ${ALL_DEPS//$'\n'/ } "
  case "$ALL_DEPS" in
    *' eslint '* )
      echo D: $FUNCNAME: 'Project already takes care of the eslint version,' \
        'no need for us to adjust.'
      return 0;;
  esac

  set --
  local RULESET="$(<package.json jq --raw-output .eslintConfig.extends)"
  local WANT_ESLINT_VER=
  case "$RULESET" in
    nodejs-pmb )
      set -- "$@" 'eslint-pretty-pmb@latest' 'glob@^15.0.3'
      WANT_ESLINT_VER=8;;
  esac

  if [ -z "$WANT_ESLINT_VER" ]; then
    echo D: $FUNCNAME: "No adjustment required for ruleset '$RULESET'."
    return 0
  fi

  set -- "eslint@$WANT_ESLINT_VER" "$@"
  echo D: $FUNCNAME: "Ruleset '$RULESET' => install: $*"
  npm install --no-fund --global "$@" |&
    sed -re '/^npm warn deprecated /d; /^\s*$/d'
  ghciu -Q vdo npm config get prefix
  ghciu -Q vdo which -a eslint
  ghciu -Q vdo eslint --version
}








adjust_eslint_version "$@"; exit $?
