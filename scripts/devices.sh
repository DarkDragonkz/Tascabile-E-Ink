# Schermi dei Kindle supportati: l'unica tabella per gli script degli emulatori (si carica con
# `source`).
# Colorsoft: la misura che KOReader legge sul Kindle vero ("framebuffer resolution" nel crash.log),
# non i 1264x1680 dichiarati per il pannello. Paperwhite 2024: misura dichiarata, non letta da KOReader.
DPI=300

# device_size NOME -> W, H, COLOR
device_size() {
    case "$1" in
        colorsoft) W=1272 H=1696 COLOR=true ;;
        paperwhite3|paperwhite4) W=1072 H=1448 COLOR=false ;;
        paperwhite5) W=1236 H=1648 COLOR=false ;;
        paperwhite2024) W=1264 H=1680 COLOR=false ;;
        *) echo "dispositivo sconosciuto: $1"; exit 64 ;;
    esac
}
