#!/bin/bash
# The container's health check. Healthy means someone opening the stream would
# get a working desktop:
#
#   1. the published port answers (the streaming server, or the sign-in proxy
#      with AUTH=oidc). Any HTTP answer counts, a login page included.
#   2. with the sign-in proxy in front, the streaming server behind it answers
#      too, because the proxy alone would still show its sign-in page.
#   3. Wine's desktop is running (bnet-session.exe, see start.sh).
#
# Battle.net itself is not checked: it exits on purpose while a game runs and
# start.sh brings it back. A locked container (a mistake in the settings)
# serves nothing and so reports unhealthy, with the reason in the log.
#
# Docker only shows the result. Nothing is restarted because of it.

answers() { curl -sk -m 5 -o /dev/null "$1"; }

answers https://127.0.0.1:3001/ || { echo "nothing answers on port 3001"; exit 1; }

inner=$(cat /run/s6/container_environment/CUSTOM_PORT 2>/dev/null)
if [ -n "$inner" ]; then
    answers "http://127.0.0.1:$inner/" || { echo "the streaming server does not answer behind the sign-in proxy"; exit 1; }
fi

ps -eo args= | grep -qE '^[A-Za-z]:.*bnet-session\.exe' || { echo "the Wine desktop is not running"; exit 1; }

echo "ok"
