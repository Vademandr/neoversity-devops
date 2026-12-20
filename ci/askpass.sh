#!/bin/sh
case "$1" in
    *Username*) printf '%s\n' "$GH_USER" ;;
    *Password*) printf '%s\n' "$GH_TOKEN" ;;
    *) exit 1 ;;
esac
