#!/bin/sh
# -*- coding: utf-8, tab-width: 2 -*-
exec ghciu --proj-dir="$0/.." -Q bot_cli_main "$@"; exit $?
