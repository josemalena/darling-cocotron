#!/bin/bash
# Fork: comprueba en $DISPLAY (con gestor de ventanas) cómo se identifica la ventana de una app de Darling:
# WM_CLASS («ejecutable», «darling-<bundle id>») y _DARLING_APP_NAME. Uso:
#   x11-app-identity.sh <ejecutable> <bundle id> <nombre> <orden que abre la app>
# Necesita xdotool y xprop. Cierra la app al terminar.
set -u
exe=$1 id=$(tr '[:upper:]' '[:lower:]' <<< "$2") name=$3; shift 3
"$@" < /dev/null > /dev/null 2>&1 &
pid=$!
trap 'kill $pid 2>/dev/null' EXIT
for _ in $(seq 200); do
	window=$(xdotool search --onlyvisible --class "^darling-$id\$" 2>/dev/null | head -1)
	[ -n "$window" ] && break
	sleep 0.1
done
[ -n "$window" ] || { echo "FAIL: ninguna ventana con la clase darling-$id"; exit 1; }
status=0
check() { # <propiedad> <valor esperado>
	local got
	got=$(xprop -id "$window" -notype "$1" | sed 's/^[^=]*= //')
	[ "$got" = "$2" ] && echo "PASS: $1 = $got" || { echo "FAIL: $1 = $got, se esperaba $2"; status=1; }
}
check WM_CLASS "\"$exe\", \"darling-$id\""
check _DARLING_APP_NAME "\"$name\""
exit $status
