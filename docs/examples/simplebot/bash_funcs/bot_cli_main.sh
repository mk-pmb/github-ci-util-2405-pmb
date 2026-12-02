#!/bin/bash
# -*- coding: utf-8, tab-width: 2 -*-


function bot_cli_main () {
  echo D: $FUNCNAME: "bot_name='${CFG[bot_name]}'"
  echo D: $FUNCNAME: "CI_INVOKED_IN='$CI_INVOKED_IN'"
  echo D: $FUNCNAME: "PWD='$PWD'"
  echo D: $FUNCNAME: "args: $* (n=$#)"
}










return 0
