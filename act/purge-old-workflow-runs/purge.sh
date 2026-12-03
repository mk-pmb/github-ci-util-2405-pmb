#!/bin/bash
# -*- coding: utf-8, tab-width: 2 -*-

function purge_old_wfruns () {
  local -A CFG=()
  local KEY= VAL=
  eval "CFG=( $(json_to_bash_dict_init "$INPUTS_JSON" ) )"
  SECONDS=0
  local LOGTOPIC=' purge-old-workflow-runs:'
  purge_old_wfruns__decide_logtopic || return $?
  if [ "$1" == --hide-logtopic ]; then LOGTOPIC=; shift; fi

  local CHECKNUM="$GHCIU_JOB_CHECKNUM"
  value_mustbe_simple_integer "E:$LOGTOPIC job checknum" "$CHECKNUM" \
    ge:1 || return $?

  local RUNS_BASEURL="https://api.github.com/repos/$GITHUB_REPOSITORY$(
    )/actions/runs"
  local CURL_BASE_CMD=(
    curl
    --silent
    --location
    --header "Accept: application/vnd.github+json"
    --header "Authorization: Bearer ${CFG[api_token]:-$GITHUB_TOKEN}"
    --header "X-GitHub-Api-Version: 2022-11-28"
    )

  exec 7>&1
  VAL="$GITHUB_STEP_SUMMARY"
  [ -z "$VAL" ] || exec 7> >(tee --append -- "$VAL")

  local OVERALL_TIMEOUT="${CFG[overall_timeout_seconds]}"
  value_mustbe_simple_integer "E:$LOGTOPIC overall_timeout_seconds" \
    "$OVERALL_TIMEOUT" ge:1 || return $?

  value_mustbe_simple_integer "E:$LOGTOPIC api_cooldown_seconds" \
    "${CFG[api_cooldown_seconds]}" ge:1 || return $?
  value_mustbe_simple_integer "E:$LOGTOPIC max_failed" \
    "${CFG[max_failed]}" ge:0 || return $?
  value_mustbe_simple_integer "E:$LOGTOPIC max_purged" \
    "${CFG[max_purged]}" ge:0 || return $?

  # Normalize the word lists
  cfg_include_exclude_wordlists_prepare CFG \
    branches_ \
    conclusions \
    trigger_events \
    workflows_ \
    ;

  local OLD="${CFG[older_than]}"
  [ -n "$OLD" ] || return 4$(
    echo E:$LOGTOPIC 'Missing option: older_than' >&2)
  case "$OLD" in
    *[^A-Za-z0-9,:.\ \+\-]* )
      echo E:$LOGTOPIC 'Option "older_than" contains unsupported characters.' \
        'Acceptable characters are letters (A-Z, a-z), digits (0-9),' \
        'colon (:), comma (,), full stop (.), space,' \
        'plus (+), and minus (-).' >&2
       return 4;;
    'kill:'[0-9]* ) purge_old_wfruns__force_kill "${OLD#*:}"; return $?;;
  esac
  OLD="$(date +'%FT%TZ' --utc --date="$OLD")"
  [ -n "$OLD" ] || return 4$(echo E:$LOGTOPIC >&2 \
    'Unsupported date/time format in option "older_than".')
  echo D:$LOGTOPIC "Effective older_than date: $OLD"

  local RUNS_PER_PAGE="${CFG[api_pagesize]}"
  value_mustbe_simple_integer "E:$LOGTOPIC api_pagesize" \
    "$RUNS_PER_PAGE" ge:1 || return $?

  local CONCLU="${CFG[conclusions]}"
  [ -n "$CONCLU" ] || return 4$(echo "E:$LOGTOPIC conclusions is empty!" >&2)
  [ "${CONCLU// /}" != '*' ] || return 4$(
    echo "E:$LOGTOPIC conclusions must be explicit!" >&2)
  CONCLU=" ${CONCLU} "

  local DATA_COLUMNS=(
    created_at # should be first for sorting, so we delete oldest runs first.
    event
    path
    head_branch
    conclusion
    id
    )

  local RUNS_SEARCH="$RUNS_BASEURL?status=completed&created=%3C$OLD"
  RUNS_SEARCH+="&per_page=$RUNS_PER_PAGE&page="
  local CURPG_NUM=1
  local N_TOTAL_PAGES=
  local CURPG_SAVE= CURPG_DATA=
  purge_old_wfruns__download_current_runs_page || return $?
  local N_TOTAL_RUNS="$(jq .total_count -- "$CURPG_SAVE")"
  if [ "$N_TOTAL_RUNS" == 0 ]; then
    VAL="D:$LOGTOPIC No too-old runs were found."
    echo $'\n'"$VAL"$'\n' >&7
    echo D: "$VAL"
    return 0
  fi
  [ "${N_TOTAL_RUNS:-0}" -ge 1 ] || return 4$(
    echo E:$LOGTOPIC 'Failed to count results.' >&2)
  (( N_TOTAL_PAGES = ( ( N_TOTAL_RUNS - 1 ) / RUNS_PER_PAGE ) + 1 ))
  CURPG_NUM="$N_TOTAL_PAGES"
  local N_RUNS_PURGED=0
  local N_RUNS_FAILED=0
  local N_RUNS_SKIPPED=0

  local CURL_DEL_CMD=( "${CURL_BASE_CMD[@]}"
    --include # Include the HTTP response headers in the output.
    --request DELETE
    --
    )

  while [ "$CURPG_NUM" -ge 1 ]; do
    purge_old_wfruns__download_current_runs_page || return $?
    # ghciu_stepsumm_dump_textblock details_file "$CURPG_DATA"
    purge_old_wfruns__process_tsv_runs_list <"$CURPG_DATA" || return $?
    (( CURPG_NUM -= 1 ))
  done

  VAL="D:$LOGTOPIC Done. $N_TOTAL_RUNS total, $N_RUNS_PURGED purged, $(
    )$N_RUNS_FAILED failed, $N_RUNS_SKIPPED skipped."
  echo $'\n'"$VAL"$'\n' >&7
  echo D: "$VAL"
}


function purge_old_wfruns__api_cooldown () {
  [ "$SECONDS" -le "$OVERALL_TIMEOUT" ] || return 4$(echo E:$LOGTOPIC >&2 \
    echo E:$LOGTOPIC 'Abort: Exceeded overall_timeout_seconds.')
  sleep "${CFG[api_cooldown_seconds]}s" || return 4$(echo E:$LOGTOPIC >&2 \
    "Failed to let the API cool down after downloading $RUNS_URL")
}


function purge_old_wfruns__download_current_runs_page () {
  [ -z "$N_TOTAL_PAGES" ] || purge_old_wfruns__api_cooldown || return $?
  CURPG_SAVE="tmp.runs-pg-$CURPG_NUM.json"
  CURPG_DATA="tmp.runs-pg-$CURPG_NUM.tsv"
  local RUNS_URL="$RUNS_SEARCH$CURPG_NUM"
  if [ -s "$CURPG_SAVE" ]; then
    echo D:$LOGTOPIC "We already have page $CURPG_NUM."
    return 0
  fi
  echo D:$LOGTOPIC "Downloading list of too-old CI runs:" \
    "page $CURPG_NUM of ${N_TOTAL_PAGES:-unknown}."
  wget --quiet --output-document="$CURPG_SAVE" -- "$RUNS_URL" || return $?$(
    echo E:$LOGTOPIC "Failed to download $RUNS_URL" >&2)
  local JQ="${DATA_COLUMNS[*]}"
  JQ="${JQ// /, .}"
  JQ=".workflow_runs[] | [.$JQ] | @tsv"
  jq --raw-output "$JQ" -- "$CURPG_SAVE" \
    | sort --version-sort >"$CURPG_DATA" || return $?$(
    echo E:$LOGTOPIC "Failed to extract data from $RUNS_URL" >&2)
}


function purge_old_wfruns__process_tsv_runs_list () {
  local -A ROW=()
  local BUF= KEY= VAL= WFBN= SKIP= RV= HEAD= BODY=
  while IFS= read -r BUF; do
    [ "$N_RUNS_FAILED" -lt "${CFG[max_failed]}" ] || return 4$(
      echo E:$LOGTOPIC "Abort: We have encountered $N_RUNS_FAILED" \
        "≥ max_failed = ${CFG[max_failed]} failures." >&2)
    [ "$N_RUNS_PURGED" -lt "${CFG[max_purged]}" ] || return 4$(
      echo E:$LOGTOPIC "Abort: We have purged $N_RUNS_PURGED" \
        "≥ max_purged = ${CFG[max_purged]} workflow runs." >&2)

    purge_old_wfruns__api_cooldown || return $?
    ROW=()
    for KEY in "${DATA_COLUMNS[@]}"; do
      VAL="${BUF%%$'\t'*}"
      [ "$VAL" == "$BUF" ] && BUF=
      BUF="${BUF#*$'\t'}"
      ROW["$KEY"]="$VAL"
    done
    [ -z "$BUF" ] || return $?$(
      echo E:$LOGTOPIC "Unexpected left-over TSV column data: $BUF" >&2)
    VAL=
    local -p | grep ROW

    SKIP=
    [ "${ROW[id]}" != "$CHECKNUM" ] \
      || [[ "$CONCLU" == *,SELF,* ]] || SKIP+=',SELF'
    [[ "$CONCLU" == *" ${ROW[conclusion]} "* ]] || SKIP+=',conclusion'
    [ "${CFG[trigger_events]}" == '*' ] || \
      [[ "${CFG[trigger_events]}" == *" ${ROW[event]} "* ]] || SKIP+=',event'

    cfg_include_exclude_wordlists_check CFG \
      branches_ "${ROW[head_branch]}" || SKIP+=',branch'

    WFBN="$(basename -- "${ROW[path]}")"
    WFBN="${WFBN%.yaml}"
    WFBN="${WFBN%.yml}"
    cfg_include_exclude_wordlists_check CFG \
      workflows_ "$WFBN" || SKIP+=',workflow'

    KEY="$RUNS_BASEURL/${ROW[id]}"
    if [ -n "$SKIP" ]; then
      (( N_RUNS_SKIPPED += 1 ))
      echo D:$LOGTOPIC "Skip (${SKIP#,}): $KEY"
      continue
    fi

    BUF="$("${CURL_DEL_CMD[@]}" "$KEY")"
    RV=$?
    BUF="${BUF//$'\r'/}"
    if [ "$RV" != 0 ]; then
      echo W:$LOGTOPIC "Failed to delete $KEY (rv=$RV)" >&2
      echo W:$LOGTOPIC "API response as base64: $(
        echo "$BUF" | base64 --wrap=9009009009)" >&2
      (( N_RUNS_FAILED += 1 ))
      continue
    fi

    HEAD="${BUF%%$'\n\n'*}"
    [ "$HEAD" == "$BUF" ] && BUF=
    BODY="${BUF#*$'\n\n'}"

    if [ "${HEAD:0:11}" == 'HTTP/2 404 ' ]; then
      echo D:$LOGTOPIC "Missing in action: $KEY"
      (( N_RUNS_PURGED += 1 ))
      continue
    fi
    if [ -z "$BODY" -a "${HEAD:0:11}" == 'HTTP/2 204 ' ]; then
      echo D:$LOGTOPIC "Deleted: $KEY"
      (( N_RUNS_PURGED += 1 ))
      continue
    fi

    case "$BODY" in
      '{'*'"message":'*'}'* )
        echo E:$LOGTOPIC 'Unexpected API reply:' \
          "[${HEAD%%$'\n'*}] ${BODY//$'\n'/ }" >&2
        return 4;;
    esac

    echo E:$LOGTOPIC "Unexpected API reply" >&2
    echo W:$LOGTOPIC "API response headers (${#HEAD} bytes) as base64: $(
      echo "$HEAD" | base64 --wrap=9009009009)" >&2
    echo W:$LOGTOPIC "API response body (${#BODY} bytes) as base64: $(
      echo "$BODY" | base64 --wrap=9009009009)" >&2
    return 4
  done
}


function purge_old_wfruns__decide_logtopic () {
  local WF="$GITHUB_WORKFLOW"
  WF="${WF,,}"
  WF="${WF//[_.-]/}"
  # echo D: $FUNCNAME: "WF='$WF'"
  case "$WF" in
    */clean*oldworkflow* | \
    */pruneoldworkflow* | \
    */purgeoldworkflow* | \
    */wipeoldworkflow* | \
    . )
      # Workflows with names like these probably won't do much else,
      # so there's no need to include a (potentially confusing because
      # different) topic in log messages.
      LOGTOPIC=;;
  esac
}


function purge_old_wfruns__force_kill () {
  exec >&7 2>&1
  local RUN_ID="$*"
  set -- ${RUN_ID//[^0-9]/ }
  echo
  echo "Force-canceling these $# workflow run(s): $*"
  echo
  [ "$#" -ge 1 ] || return 0
  local CURL_KILL_CMD=( "${CURL_BASE_CMD[@]}"
    --show-error
    --request POST
    --
    )
  local VAL=
  for RUN_ID in "$@"; do
    VAL="/$RUN_ID/force-cancel"
    echo -n "* POST […$VAL]"
    VAL="$RUNS_BASEURL$VAL"
    echo -n "($VAL) &rarr; "'`'
    ( "${CURL_KILL_CMD[@]}" "$VAL" || echo E: "curl rv=$?" ) |
      sed -re '/^ +"documentation_url": *"[^"]+",$/d' |
      tr -s '\r\n \t' ' '
    echo '`'
  done
  echo
}

















purge_old_wfruns "$@"; exit $?
