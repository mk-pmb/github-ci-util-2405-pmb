#!/bin/bash
# -*- coding: utf-8, tab-width: 2 -*-


function ghciu_cli_main () {
  export LANG{,UAGE}=en_US.UTF-8  # make error messages search engine-friendly
  local DBGLV="${DEBUGLEVEL:-0}"
  local GHCIU_DIR="$(readlink -m -- "$BASH_SOURCE"/..)"
  local CI_FUNCD="$GHCIU_DIR/bash_funcs"
  local -A CFG=() MEM=( [start_uts]="$EPOCHSECONDS" )
  CFG[task_done_report_file]='/dev/stdout'
  source -- "$CI_FUNCD"/ci_cli_init.sh || return $?

  local CI_PROJECT_DIR=
  local KEY= VAL=
  while [ -n "$1" ]; do
    case "$1" in
      --ignore-local-config | \
      '' ) echo E: "Option is deprecated: $1" >&2; return 4;;
    esac
    VAL="${1#*=}"
    case "$1=" in
      --proj-dir=*/..= ) # see docs/examples/simplebot/bot.sh
        CI_PROJECT_DIR="$(readlink -m -- "$VAL")";;
      --proj-dir=* )
        CI_PROJECT_DIR="$(cd -- "$VAL" && echo "$PWD")";;
      --chdir=* ) cd -- "${VAL:-.}" || return $?;;
      * ) break;;
    esac
    # Only complain about missing value once we're sure it's one of the
    # options matched above (i.e. did not `break`):
    [ -n "$VAL" ] || return 4$(echo E: "Empty value for ption ${1%%=*}!" >&2)
    shift
  done
  [ -n "$CI_PROJECT_DIR" ] || CI_PROJECT_DIR="$(
    git rev-parse --show-toplevel 2>/dev/null || echo "$PWD")"
  [ -d "$CI_PROJECT_DIR" ] || return 4$(
    echo E: "Invalid CI_PROJECT_DIR: $CI_PROJECT_DIR" >&2)
  local CI_INVOKED_IN="$PWD"

  case "$1" in
    --print-funcs-dir ) echo "$CI_FUNCD"; return $?;;
    --print-ghciu-dir ) echo "$GHCIU_DIR"; return $?;;
    --print-proj-dir ) echo "$CI_PROJECT_DIR"; return $?;;
  esac

  source_these_files --lib "$CI_FUNCD"/*.sh || return $?
  source_additional_bash_funcs_files --had="$GHCIU_DIR" \
    "$CI_PROJECT_DIR" \
    . || return $?
  ghciu_cli_init_before_config || return $?

  [ "$1" != . ] || while shift && [ "$#" -ge 1 ]; do case "$1" in
    . ) shift; break;;
    *=* ) CFG["${1%%=*}"]="${1#*=}";;
    * ) source_these_files --ci-dot "$1" || return $?;;
  esac; done

  local CI_LOG="${CFG[ci-log]}"
  unset CFG[ci-log]
  while [ -n "$1" ]; do case "$1" in
    --no-log ) shift; CI_LOG='/dev/null';;
    -q | --succeed-quietly ) shift; CFG[task_done_report_file]='/dev/null';;
    -Q ) shift; set -- -q --no-log "$@";;
    * ) break;;
  esac; done
  ghciu_decide_logs_dir || return $?$(
    echo E: 'Failed to decide the directory for log files.' >&2)
  case "$1" in
    --print-logs-dir ) echo "${CFG[logsdir]}"; return $?;;
  esac

  [ "$1" != -- ] || shift
  local CI_TASK="$1"; shift
  [ -n "$CI_TASK" ] || CI_TASK="${CFG[default_task]}"
  [ -n "$CI_TASK" ] || CI_TASK='default_task'
  case "$CI_TASK" in
    '' ) ;;
    ghciu+s://* | \
    proj+s://* | \
    '' ) set -- . "${CI_TASK/+s/}" "$@"; CI_TASK='chdir_relative_and_source';;
  esac
  case "$CI_TASK" in
    ghciu://* ) CI_TASK="$GHCIU_DIR${CI_TASK#*/}";;
    proj://* ) CI_TASK="$CI_PROJECT_DIR${CI_TASK#*/}";;
  esac
  [ "$(type -t "ghciu_$CI_TASK")" == function ] && CI_TASK="ghciu_$CI_TASK"

  CI_LOG="$(ghciu_decide_logfile_name "$CI_TASK"
    )" || return $?$(echo E: "Failed to decide logfile destination!" >&2)
  >>"$CI_LOG" || return $?$(echo E: "Cannot write to CI log: $CI_LOG" >&2)

  export CI_FUNCD
  export CI_INVOKED_IN
  export CI_LOG
  export CI_PROJECT_DIR
  export CI_TASK
  export GHCIU_DIR

  ( # <-- Force a subshell but keep stdin connected.
    ghciu_magic_cilog_tee "$CI_LOG" "$CI_TASK" "$@"
  ); local RV=$?
  wait # … for tee to finish writing
  sleep 0.2s # wait a bit more for tee output to flush
  cd -- "$CI_INVOKED_IN" || echo W: >&2 \
    "Failed to chdir back to our original working directory:" \
    "$CI_INVOKED_IN — this will probably mess with logging."
  if [ "$RV" == 0 ]; then
    VAL="D: Task done:$(printf ' ‹%s›' "$CI_TASK" "$@")"
    echo "$VAL" >>"$CI_LOG"
    echo "$VAL" >>"${CFG[task_done_report_file]}"
    # ^-- We cannot use tee because depending on whether
    #     CFG[task_done_report_file] is /dev/stdout we'd need to either
    #     omit it from the tee arguments or mute tee's default output.
    ghciu_ensure_stepsumm_size_limit || return $?
    return 0
  fi
  VAL="E: Task failed (rv=$RV):$(printf ' ‹%s›' "$CI_TASK" "$@")"$'\v'
  VAL="${VAL:0:500}…"
  VAL="${VAL%$'\v…'}"
  VAL="${VAL%$'\v'}"
  echo "$VAL" >&2
  echo "$VAL" >>"$CI_LOG"

  if [ -z "$GITHUB_STEP_SUMMARY" ]; then
    true
  elif [[ "$CI_LOG" == /dev/* ]]; then
    true
  elif [ -f "$CI_LOG" ]; then
    FAIL_REPORT_TITLE="$VAL" ci_fail_log_summary
  fi

  return "$RV"
}


ghciu_cli_main "$@"; exit $?
