#!/bin/bash
# Emulatore KOReader *isolato* per Tascabile (WSL).
#
# A differenza di emulatore.sh non tocca ~/koreader/plugins né ~/koplugins, che sono
# condivisi con altre sessioni (LibriMela): usa una copia propria di KOReader in
# $ISO (cartelle reali, nessun symlink verso i plugin condivisi), un display proprio
# e chiude soltanto i propri processi.
#
# Cartelle e display sono sempre propri: KODEV e DISP vanno passati (~/koreader-dev è
# dell'utente e non si tocca), ISO e OUT per default stanno dentro KODEV. Esempio:
#   KODEV=~/tasc-dev ISO=~/tasc-dev/emu-iso/koreader OUT=~/tasc-dev/out DISP=:77 \
#       scripts/emu-iso.sh start colorsoft prova
#
# Uso (dentro WSL):
#   emu-iso.sh setup                 copia l'emulatore compilato in $ISO (una volta)
#   emu-iso.sh librimela DIR         installa LibriMela da una cartella già estratta;
#                                    "none" lo toglie. git non gira dentro WSL su /mnt/d:
#                                    estrarre da Windows, per esempio
#                                    git -C D:\...\LibriMela archive REF | wsl -d Ubuntu-24.04
#                                      -- bash -c 'mkdir -p ~/lm-REF && tar -x -C ~/lm-REF'
#                                    poi: emu-iso.sh librimela ~/lm-REF
#   emu-iso.sh sync                  copia il plugin di questo repository in $ISO
#   emu-iso.sh start DEVICE PROFILO  sync + avvio senza finestra; DEVICE =
#                                    colorsoft (1272x1696, colori) | paperwhite
#                                    (1236x1648, bianco e nero) | paperwhite3 | paperwhite5
#                                    | paperwhite2024 (scripts/devices.sh); PROFILO = nome della
#                                    cartella in $KODEV/ko_home_iso_* (creata se manca)
#   emu-iso.sh stop                  chiude solo questo emulatore (pid salvati)
#   emu-iso.sh tap X Y | hold X Y | swipe X1 Y1 X2 Y2 | key TASTO | type TESTO
#   emu-iso.sh shot NOME             screenshot in $OUT/NOME.png
#   emu-iso.sh log [N] | errors
#
# Variabili: PLUGINS_OFF="librimela" disattiva plugin nel profilo nuovo;
# NIGHT=1 profilo nuovo in modalità notte; LANG_UI=en per l'inglese.
# NOSYNC=1 avvia senza copiare il plugin del repo (prova di aggiornamento da una release).
# KINDLEFS=1: i file aperti e poi sostituiti non si leggono più, come sul Kindle (scripts/kindlefs.c).
# OFFLINE=1 avvia KOReader senza Internet (scripts/nonet.c in LD_PRELOAD), per gli stati offline.
# FAKEGW=1 avvia il Network Gateway di prova (scripts/fake_gateway.py: serie generate,
# nessuna richiesta alla fonte reale) e lo rende raggiungibile come gateway.prova.test.
# Con FAKEGW=1, FAKEGW_SLOW=N limita a N byte/s le letture da Internet (es. GitHub), per
# vedere l'avanzamento di un aggiornamento OTA.
set -u
case "${1:-}" in ""|-h|help) sed -n '2,40p' "$0"; exit 64 ;; esac
if [ -z "${KODEV:-}" ] || [ -z "${DISP:-}" ]; then
    echo "passa KODEV (una cartella tua) e DISP (un display tuo, es. :77): vedi emu-iso.sh help"; exit 64
fi
case "${KODEV%/}" in "$HOME/koreader-dev") echo "KODEV: ~/koreader-dev è dell'utente, usa una cartella tua"; exit 64 ;; esac
SRC_EMU="${SRC_EMU:-$HOME/koreader/koreader-emulator-x86_64-linux-gnu-debug/koreader}"
ISO="${ISO:-$KODEV/emu-iso/koreader}"
REPO="$(cd "$(dirname "$(readlink -f "$0")")/.." && pwd)"
OUT="${OUT:-$KODEV/out/tascabile-iso}"
mkdir -p "$OUT"
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin

x() { DISPLAY=$DISP "$@"; }

source "$REPO/scripts/devices.sh"

case "${1:-}" in
    setup)
        [ -d "$ISO" ] && { echo "esiste già: $ISO"; exit 0; }
        mkdir -p "$(dirname "$ISO")"
        cp -rL "$SRC_EMU" "$ISO"
        # only KOReader's own plugins: no links to shared development plugins
        for p in "$ISO"/plugins/*.koplugin; do
            case "$(basename "$p")" in
                tascabile.koplugin|librimela.koplugin|simpleui.koplugin|applebooks-experience.koplugin|tachikindle.koplugin|helloworld.koplugin) rm -rf "$p" ;;
            esac
        done
        echo "copiato in $ISO" ;;
    librimela)
        dir="${2:?cartella con LibriMela già estratto, oppure none}"
        if [ "$dir" = none ]; then
            rm -rf "$ISO/plugins/librimela.koplugin"; echo "LibriMela tolto"; exit 0
        fi
        # never run git here: an archive of /mnt/d is extracted from Windows (see header)
        [ -d "$dir" ] || { echo "non è una cartella: $dir (estrarre LibriMela da Windows, vedi l'intestazione)"; exit 64; }
        src="$(find "$dir" -maxdepth 4 -type d -name 'librimela.koplugin' | head -1)"
        [ -n "$src" ] || { echo "librimela.koplugin non trovato in $dir"; exit 1; }
        rm -rf "$ISO/plugins/librimela.koplugin"
        cp -r "$src" "$ISO/plugins/librimela.koplugin"
        # LibriMela's fonts (Inter, serif families) live next to the plugin
        [ -d "$(dirname "$(dirname "$src")")/fonts" ] && cp -r "$(dirname "$(dirname "$src")")/fonts/." "$ISO/fonts/"
        echo "LibriMela installato da $dir" ;;
    sync)
        rsync -a --delete "$REPO/tascabile.koplugin/" "$ISO/plugins/tascabile.koplugin/" ;;
    start)
        case "${2:-colorsoft}" in
            paperwhite) device_size paperwhite5 ;;
            *) device_size "${2:-colorsoft}" ;;
        esac
        prof="$KODEV/ko_home_iso_${3:-${2:-colorsoft}}"
        # NOSYNC=1: keep the installed plugin (e.g. an old release, to test updating)
        [ "${NOSYNC:-0}" = 1 ] || "$0" sync
        mkdir -p "$prof/books"
        if [ ! -e "$prof/settings.reader.lua" ]; then
            dis='["kindlemtp"] = true'
            for p in ${PLUGINS_OFF:-}; do dis="$dis, [\"$p\"] = true"; done
            night=false; [ "${NIGHT:-0}" = 1 ] && night=true
            # home_dir: LibriMela scans it for books (otherwise KOReader's own folder)
            printf 'return {\n    ["quickstart_shown_version"] = 999999999999,\n    ["home_dir"] = "%s",\n    ["language"] = "%s",\n    ["color_rendering"] = %s,\n    ["night_mode"] = %s,\n    ["plugins_disabled"] = { %s },\n}\n' \
                "$prof/books" "${LANG_UI:-it}" "$COLOR" "$night" "$dis" > "$prof/settings.reader.lua"
        fi
        "$0" stop >/dev/null 2>&1
        sleep 1
        if pgrep -f "Xvfb $DISP " >/dev/null; then
            echo "display $DISP già in uso (un altro emulatore?): scegli DISP=:NN"; exit 1
        fi
        setsid nohup Xvfb $DISP -screen 0 ${W}x${H}x24 -nolisten tcp >/dev/null 2>&1 &
        echo $! > "$OUT/xvfb.pid"
        sleep 1
        cd "$ISO" || exit 1
        unset WAYLAND_DISPLAY
        export SDL_VIDEO_DRIVER=x11 DISPLAY=$DISP KO_HOME="$prof"
        # OFFLINE=1: no Internet for this KOReader only (scripts/nonet.c via
        # LD_PRELOAD: names don't resolve, IP connections are refused; the X
        # display and local sockets keep working)
        PRELOAD=""
        if [ "${OFFLINE:-}" = 1 ]; then
            PRELOAD="$KODEV/nonet.so"
            gcc -shared -fPIC -o "$PRELOAD" "$REPO/scripts/nonet.c" -ldl || exit 1
        fi
        # FAKEGW=1: Network Gateway di prova (scripts/fake_gateway.py, dati in
        # $KODEV/fakegw) su https://gateway.prova.test:8443; scripts/provagw.c
        # risolve i nomi e aggiunge la CA di prova solo per questo KOReader
        if [ "${FAKEGW:-}" = 1 ]; then
            FGW="$KODEV/fakegw"; mkdir -p "$FGW"
            if ! pgrep -f "fake_gateway.py $FGW" >/dev/null; then
                KO_CA_BUNDLE="$ISO/data/ca-bundle.crt" setsid nohup python3 "$REPO/scripts/fake_gateway.py" "$FGW" \
                    > "$FGW/server.log" 2>&1 < /dev/null &
                sleep 2
            fi
            gcc -shared -fPIC -o "$KODEV/provagw.so" "$REPO/scripts/provagw.c" -ldl || exit 1
            PRELOAD="$KODEV/provagw.so"
            export FAKEGW_CA="$FGW/bundle.crt" FAKEGW_PORT=8443 FAKEGW_BLOCK="${FAKEGW_BLOCK:-1}"
            [ "$FAKEGW_BLOCK" = 1 ] || unset FAKEGW_BLOCK
        fi
        # KINDLEFS=1: a file replaced or deleted while open can no longer be read, as on the
        # Kindle's user storage (scripts/kindlefs.c)
        if [ "${KINDLEFS:-}" = 1 ]; then
            gcc -shared -fPIC -o "$KODEV/kindlefs.so" "$REPO/scripts/kindlefs.c" -ldl || exit 1
            PRELOAD="$PRELOAD $KODEV/kindlefs.so"
        fi
        LD_PRELOAD="$PRELOAD" EMULATE_READER_W=$W EMULATE_READER_H=$H EMULATE_READER_DPI=$DPI \
            setsid ./luajit reader.lua -d "$prof/books" > "$OUT/emulator.log" 2>&1 < /dev/null &
        echo $! > "$OUT/reader.pid"
        sleep 3 # lets setsid detach before a short-lived `wsl` call ends and kills the session
        echo "avviato: $2 profilo $prof display $DISP (log $OUT/emulator.log)" ;;
    stop)
        for f in reader xvfb; do
            [ -e "$OUT/$f.pid" ] && kill "$(cat "$OUT/$f.pid")" 2>/dev/null
            rm -f "$OUT/$f.pid"
        done
        true ;;
    tap) x xdotool mousemove "$2" "$3" click 1 ;;
    hold) x xdotool mousemove "$2" "$3" mousedown 1 sleep 1.2 mouseup 1 ;;
    swipe) x xdotool mousemove "$2" "$3" mousedown 1 mousemove --sync "$4" "$5" mouseup 1 ;;
    key) x xdotool key "$2" ;;
    type) shift; x xdotool type --delay 60 -- "$*" ;;
    shot) x import -window root "$OUT/$2.png" && echo "$OUT/$2.png" ;;
    log) tail -n "${2:-40}" "$OUT/emulator.log" ;;
    errors) grep -nE 'ERROR|stack traceback|attempt to (index|call|compare|perform|concatenate)|\.lua:[0-9]+: ' "$OUT/emulator.log" || echo "(nessun errore)" ;;
    *) sed -n '2,40p' "$0"; exit 64 ;;
esac
