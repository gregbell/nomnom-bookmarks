#!/bin/sh
# Follows one redirect the way a browser would: web addresses itself, anything
# else through the desktop's link handler.
to=$(curl -s -o /dev/null -w '%{redirect_url}' "$1")
case $to in
http*) curl -s -o /dev/null "$to" ;;
*) gio open "$to" ;;
esac
