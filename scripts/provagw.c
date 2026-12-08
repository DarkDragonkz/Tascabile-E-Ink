/* provagw.c: collega l'emulatore isolato al Network Gateway di prova
 * (FAKEGW=1 in emu-iso.sh, server in scripts/fake_gateway.py). Caricata con
 * LD_PRELOAD solo nel processo di KOReader:
 * - gateway.prova.test → 127.0.0.1 (stessa porta);
 * - readcomicsonline.ru, www. e cdn. → 127.0.0.1:FAKEGW_PORT, così nessuna richiesta
 *   raggiunge la fonte reale (il server di prova risponde con la verifica anti-bot);
 * - graphql.anilist.co → 127.0.0.1:FAKEGW_PORT: l'AniList di prova del server, nessuna
 *   richiesta raggiunge AniList; con FAKEGW_ANILIST_REAL=1 invece AniList vero (solo
 *   anilist.co, per le prove con un account di prova dell'utente; le fonti restano bloccate);
 * - "data/ca-bundle.crt" si apre come FAKEGW_CA (i certificati di KOReader più la CA
 *   di prova). Il KOReader installato non cambia; ogni altro nome passa invariato,
 *   salvo con FAKEGW_BLOCK=1 (predefinito in emu-iso.sh): allora risolve solo GitHub,
 *   per le prove di aggiornamento, e nessuna fonte reale è raggiungibile;
 * - FAKEGW_SLOW=N (byte al secondo, facoltativo): le connessioni verso Internet (non
 *   127.0.0.1) leggono al più N byte al secondo, per vedere l'avanzamento di un
 *   aggiornamento OTA che a piena velocità finirebbe in meno di un secondo.
 * gcc -shared -fPIC -o provagw.so provagw.c -ldl
 */
#define _GNU_SOURCE
#include <dlfcn.h>
#include <netdb.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/socket.h>
#include <netinet/in.h>
#include <arpa/inet.h>
#include <unistd.h>

static int ends_with(const char *s, const char *suffix) {
    size_t n = strlen(s), m = strlen(suffix);
    return n >= m && strcmp(s + n - m, suffix) == 0;
}

static const char *redirect(const char *path) {
    const char *ca = getenv("FAKEGW_CA");
    if (path && ca && strcmp(path, "data/ca-bundle.crt") == 0) return ca;
    return path;
}

FILE *fopen(const char *path, const char *mode) {
    static FILE *(*real)(const char *, const char *);
    if (!real) real = dlsym(RTLD_NEXT, "fopen");
    return real(redirect(path), mode);
}

FILE *fopen64(const char *path, const char *mode) {
    static FILE *(*real)(const char *, const char *);
    if (!real) real = dlsym(RTLD_NEXT, "fopen64");
    return real(redirect(path), mode);
}

int getaddrinfo(const char *node, const char *service, const struct addrinfo *hints, struct addrinfo **res) {
    static int (*real)(const char *, const char *, const struct addrinfo *, struct addrinfo **);
    if (!real) real = dlsym(RTLD_NEXT, "getaddrinfo");
    if (node && strcmp(node, "gateway.prova.test") == 0) return real("127.0.0.1", service, hints, res);
    if (node && (strcmp(node, "readcomicsonline.ru") == 0 || strcmp(node, "www.readcomicsonline.ru") == 0
                 || strcmp(node, "cdn.readcomicsonline.ru") == 0
                 || (strcmp(node, "graphql.anilist.co") == 0 && !getenv("FAKEGW_ANILIST_REAL")))) {
        const char *port = getenv("FAKEGW_PORT");
        return real("127.0.0.1", port ? port : "8443", hints, res);
    }
    /* FAKEGW_BLOCK=1: no other source is reachable (only GitHub, for the updates) */
    if (node && getenv("FAKEGW_BLOCK") && strcmp(node, "localhost") != 0 && strcmp(node, "127.0.0.1") != 0
        && strcmp(node, "github.com") != 0 && !ends_with(node, ".github.com") && !ends_with(node, ".githubusercontent.com")
        && !(getenv("FAKEGW_ANILIST_REAL") && (strcmp(node, "anilist.co") == 0 || ends_with(node, ".anilist.co"))))
        return EAI_NONAME;
    return real(node, service, hints, res);
}

/* FAKEGW_SLOW: rate limit on reads from TCP peers outside 127.0.0.0/8 */
static long slow_rate(void) {
    static long rate = -1;
    if (rate < 0) { const char *v = getenv("FAKEGW_SLOW"); rate = v ? atol(v) : 0; }
    return rate;
}

static int remote_socket(int fd) {
    struct sockaddr_storage peer;
    socklen_t len = sizeof(peer);
    if (getpeername(fd, (struct sockaddr *)&peer, &len) != 0) return 0;
    if (peer.ss_family == AF_INET)
        return (ntohl(((struct sockaddr_in *)&peer)->sin_addr.s_addr) >> 24) != 127;
    if (peer.ss_family == AF_INET6)
        return memcmp(&((struct sockaddr_in6 *)&peer)->sin6_addr, &in6addr_loopback, sizeof(in6addr_loopback)) != 0;
    return 0;
}

static size_t throttle(int fd, size_t n, int *slow) {
    *slow = slow_rate() > 0 && remote_socket(fd);
    return (*slow && n > 2048) ? 2048 : n;
}

static void pause_for(int slow, ssize_t got) {
    if (slow && got > 0) usleep((useconds_t)((double)got * 1000000.0 / slow_rate()));
}

ssize_t read(int fd, void *buf, size_t n) {
    static ssize_t (*real)(int, void *, size_t);
    if (!real) real = dlsym(RTLD_NEXT, "read");
    if (slow_rate() <= 0) return real(fd, buf, n);
    int slow;
    ssize_t got = real(fd, buf, throttle(fd, n, &slow));
    pause_for(slow, got);
    return got;
}

ssize_t recv(int fd, void *buf, size_t n, int flags) {
    static ssize_t (*real)(int, void *, size_t, int);
    if (!real) real = dlsym(RTLD_NEXT, "recv");
    if (slow_rate() <= 0) return real(fd, buf, n, flags);
    int slow;
    ssize_t got = real(fd, buf, throttle(fd, n, &slow), flags);
    pause_for(slow, got);
    return got;
}
