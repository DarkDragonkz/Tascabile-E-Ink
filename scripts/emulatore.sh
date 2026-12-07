#!/bin/bash
# Prova di Tascabile nell'emulatore di KOReader (WSL, ambiente ~/koreader-dev).
#
# Uso (dentro WSL):
#   emulatore.sh sync              copia il plugin di questo repository in ~/koplugins
#   emulatore.sh start [DEVICE]    sync + avvia l'emulatore senza finestra (Xvfb :77);
#                                  DEVICE = colorsoft (1264x1680, 300 dpi, colori, predefinito)
#                                         | paperwhite (1072x1448, 300 dpi, bianco e nero:
#                                           Paperwhite 3/4, il più piccolo supportato)
#                                         | paperwhite5 (1236x1648, bianco e nero)
#                                  resta in primo piano finché l'emulatore gira
#   emulatore.sh stop              chiude emulatore e Xvfb
#   emulatore.sh tap X Y           tocco (clic) alle coordinate dello schermo
#   emulatore.sh hold X Y          pressione lunga
#   emulatore.sh swipe X1 Y1 X2 Y2 scorrimento
#   emulatore.sh key TASTO         tasto (xdotool: F1 = Menu, Escape, Return, BackSpace…)
#   emulatore.sh type TESTO        scrive del testo
#   emulatore.sh shot NOME         screenshot in $OUT/NOME.png
#   emulatore.sh log [N]           ultime N righe del registro (predefinito 40)
#   emulatore.sh errors            righe di errore Lua nel registro
#
# Profilo separato ($KO_HOME_TASC) con SimpleUI, Apple Books, TachiKindle e kindlemtp
# disattivati: si prova Tascabile da solo. Con TASCABILE_ALL=1 restano tutti attivi.
# SUI_DIR=/percorso/simpleui.koplugin: usa quella SimpleUI (es. un ramo di sviluppo)
# al posto di quella in ~/koplugins, solo per questa sessione dell'emulatore.
set -u
source "$HOME/koreader-dev/env.sh"
REPO="$(cd "$(dirname "$(readlink -f "$0")")/.." && pwd)"
OUT="${OUT:-$KODEV/out/tascabile}"
DEVICE="${2:-colorsoft}"
[ "${1:-}" = start ] || DEVICE="$(cat "$KODEV/out/tascabile/device" 2>/dev/null || echo colorsoft)"
case "$DEVICE" in
    colorsoft) W=1264 H=1680 COLOR=true ;;
    paperwhite) W=1072 H=1448 COLOR=false ;;
    paperwhite5) W=1236 H=1648 COLOR=false ;;
    *) echo "dispositivo sconosciuto: $DEVICE"; exit 64 ;;
esac
DPI=300
# one profile per device: colour rendering and screen-dependent caches stay separate
KO_HOME_TASC="${KO_HOME_TASC:-$KODEV/ko_home_tascabile_$DEVICE}"
DISP=:77
mkdir -p "$OUT"

sync_plugin() {
    mkdir -p "$PLUGINS_DIR/tascabile.koplugin"
    rsync -a --delete "$REPO/tascabile.koplugin/" "$PLUGINS_DIR/tascabile.koplugin/"
    "$KODEV/link-plugins.sh" >/dev/null
    if [ -n "${SUI_DIR:-}" ]; then
        ln -sfn "$SUI_DIR" "$KOREADER/plugins/simpleui.koplugin"
    elif [ -d "$PLUGINS_DIR/simpleui.koplugin" ]; then
        ln -sfn "$PLUGINS_DIR/simpleui.koplugin" "$KOREADER/plugins/simpleui.koplugin"
    fi
}

profile() {
    mkdir -p "$KO_HOME_TASC"
    local s="$KO_HOME_TASC/settings.reader.lua"
    if [ ! -e "$s" ]; then
        local disabled='["kindlemtp"] = true'
        if [ "${TASCABILE_ALL:-0}" != 1 ]; then
            disabled='["simpleui"] = true, ["applebooks-experience"] = true, ["tachikindle"] = true, ["kindlemtp"] = true'
        fi
        printf 'return {\n    ["quickstart_shown_version"] = 999999999999,\n    ["language"] = "it",\n    ["color_rendering"] = %s,\n    ["plugins_disabled"] = { %s },\n}\n' "$COLOR" "$disabled" > "$s"
    fi
}

x() { DISPLAY=$DISP "$@"; }

case "${1:-}" in
    sync) sync_plugin ;;
    start)
        [ "${NOSYNC:-0}" = 1 ] || sync_plugin   # NOSYNC=1: keep local edits in ~/koplugins
        profile
        echo "$DEVICE" > "$OUT/device"
        pkill -f "Xvfb $DISP " 2>/dev/null; sleep 0.5
        Xvfb $DISP -screen 0 ${W}x${H}x24 -nolisten tcp >/dev/null 2>&1 &
        echo $! > "$OUT/xvfb.pid"
        sleep 1
        cd "$KOREADER" || exit 1
        unset WAYLAND_DISPLAY
        export SDL_VIDEO_DRIVER=x11 DISPLAY=$DISP KO_HOME="$KO_HOME_TASC"
        mkdir -p "$KODEV/books"
        echo "emulatore avviato (log: $OUT/emulator.log)"
        echo $$ > "$OUT/kodev.pid"   # exec keeps this PID
        exec ./kodev run -b -W $W -H $H -D $DPI "$KODEV/books" > "$OUT/emulator.log" 2>&1 < /dev/null
        ;;
    stop)
        # only this emulator: other KOReader instances (LibriMela's chat on :79, emu-iso.sh
        # on :87) must keep running. A reader belongs to us if its DISPLAY is ours.
        for p in $(pgrep -f "reader.lua"); do
            tr '\0' '\n' < "/proc/$p/environ" 2>/dev/null | grep -qx "DISPLAY=$DISP" && kill "$p" 2>/dev/null
        done
        [ -e "$OUT/kodev.pid" ] && kill "$(cat "$OUT/kodev.pid")" 2>/dev/null
        [ -e "$OUT/xvfb.pid" ] && kill "$(cat "$OUT/xvfb.pid")" 2>/dev/null
        pkill -f "Xvfb $DISP " 2>/dev/null
        rm -f "$OUT/kodev.pid"
        true ;;
    tap) x xdotool mousemove "$2" "$3" click 1 ;;
    hold) x xdotool mousemove "$2" "$3" mousedown 1 sleep 1.2 mouseup 1 ;;
    swipe) x xdotool mousemove "$2" "$3" mousedown 1 mousemove --sync "$4" "$5" mouseup 1 ;;
    key) x xdotool key "$2" ;;
    type) shift; x xdotool type --delay 60 -- "$*" ;;
    shot) x import -window root "$OUT/$2.png" && echo "$OUT/$2.png" ;;
    log) tail -n "${2:-40}" "$OUT/emulator.log" ;;
    errors) grep -nE 'ERROR|stack traceback|attempt to (index|call|compare|perform|concatenate)|\.lua:[0-9]+: ' "$OUT/emulator.log" || echo "(nessun errore)" ;;
    *) sed -n '2,22p' "$0"; exit 64 ;;
esac
