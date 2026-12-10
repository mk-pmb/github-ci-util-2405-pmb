#!/bin/bash
# -*- coding: utf-8, tab-width: 2 -*-


function ibm_audit_ci__cli_init () {
  export LANG{,UAGE}=en_US.UTF-8  # make error messages search engine-friendly
  local SELFFILE="$(readlink -m -- "$BASH_SOURCE")"
  local GHCIU_DIR="${SELFFILE%/*/*}"
  source -- "$GHCIU_DIR"/act/install/lib_report.sh --lib || return $?
  exec </dev/null
  local AC_APPNAME='IBM audit-ci'

  [ -n "$CI" ] || return 0$(
    echo W: "Skipping audit-ci because env var CI is empty!" >&2)

  local LOGF="tmp.ibm-audit-ci.$(printf -- '%(%y%m%d-%H%M%S)T' -1).$$.log"
  >"$LOGF" || return $?
  exec &> >(tee -- "$LOGF")
  exec 7<"$LOGF"
  rm -- "$LOGF"
  ibm_audit_ci__fallible "$@" && return 0
  local RV=$?
  "$GHCIU_DIR"/bash_funcs/fmt_markdown_textblock.sh stepsumm \
    details_file "$LOGF" --title 'Audit CI Log'

  if "${SELFFILE%.sh}.bypass_fail.sh"; then
    echo W: "Bypass rule downgrades $AC_APPNAME failure to warning." >&2
    return 0
  fi

  return $RV
}


function ibm_audit_ci__fallible () {
  local KEY= VAL=
  local FLAGS=",${IBM_AUDIT_CI_FLAGS// /,},"
  local AC_MINVER=8
  local AC_VER="$GHCIU_AUDIT_CI_VER"
  [ "${AC_VER:-0}" -ge "$AC_MINVER" ] || AC_VER="$AC_MINVER"
  local AC_CFG="$IBM_AUDIT_CI_CFG"
  [ -n "$AC_CFG" ] || AC_CFG="$(
    grep -HFe '"$schema":' -- *audit-ci*.*son* 2>/dev/null |
      grep -Fe '"https://github.com/IBM/audit-ci/raw/main/docs/schema.json"' |
      tr '$:' '\t' | cut -sf 1)"
  [ -f "$AC_CFG" ] || AC_CFG="$GHCIU_DIR/util/ibm-audit-ci.ceson"

  local PKG_MGR='npm'
  # … except if we find files that audit-ci can use to auto-detect PKG_MGR:
  VAL='
    bun.lockb
    pnpm-lock.yaml
    yarn.lock
    '
  for VAL in $VAL; do
    [ -f "$VAL" ] || continue
    PKG_MGR=auto
    break
  done

  local AC_OPT=(
    --config "$AC_CFG"
    --package-manager "$PKG_MGR"
    )

  local BADGE=(
    lib_report__link_badge
    {error_,}title="audit-ci: ${PWD##*/}"
    icon=%shield
    error_icon=%emergency
    error_name=audit-ci
    )

  ibm_audit_ci__check_nodejs_compat || return $?
  case "$(printf -- '%(%F)T' -1):$AC_VER" in
    ????-??-??:skip ) return 0;;
    2026-12-[01]?:8 ) AC_VER+='.0.0-beta.1';;
  esac

  echo D: "Running $AC_APPNAME in '$PWD' with config '$AC_CFG'."
  if npx 'audit-ci@^'"$AC_VER" "${AC_OPT[@]}"; then
    case "$FLAGS" in
      *,no_success_badge,* ) ;;
      * ) "${BADGE[@]}" url=: >/dev/null;;
    esac
    echo D: "$AC_APPNAME passed in '$PWD'."
    return 0
  fi

  "${BADGE[@]}" >/dev/null
  echo E: "$AC_APPNAME failed in '$PWD'!" >&2
  return 8
}


function ibm_audit_ci__check_nodejs_compat () {
  local WANT="${WANT_NODEJS_VERSION:-0}"

  # want=0 means use whatever is installed, and we know we're on CI from
  # the earlier $CI check. So let's optimistically assume we have a recent
  # enough node.js.
  [ "$WANT" == 0 ] && return 0 || true

  # want>=22: Since we're on CI we cam assume node.js is somewhat recent
  # within the major version range. We can assume the minor version is
  # recent enough.
  [ "$WANT" -ge 22 ] && return 0 || true

  local MSG="$AC_APPNAME: node.js older than v22 is no longer supported."
  case "$FLAGS" in
    *,skip_on_nodejs_older_than_v22,* )
      echo W: "$MSG Skipping because flags say so." >&2
      AC_VER='skip'
      return 0;;
  esac
  echo E: "$MSG"
  return 6
}










ibm_audit_ci__cli_init "$@"; exit $?
