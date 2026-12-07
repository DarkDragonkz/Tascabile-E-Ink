/* nonet.c: "Wi-Fi connesso ma senza Internet" per l'emulatore isolato (OFFLINE=1
 * in emu-iso.sh). Caricata con LD_PRELOAD solo nel processo di KOReader: la
 * risoluzione dei nomi fallisce e le connessioni IPv4/IPv6 sono rifiutate; i
 * socket locali (display X, sottoprocessi) funzionano. Nessun effetto sul resto.
 * gcc -shared -fPIC -o nonet.so nonet.c -ldl
 */
#define _GNU_SOURCE
#include <dlfcn.h>
#include <errno.h>
#include <netdb.h>
#include <stddef.h>
#include <sys/socket.h>

int getaddrinfo(const char *node, const char *service, const struct addrinfo *hints, struct addrinfo **res) {
    (void)node; (void)service; (void)hints; (void)res;
    return EAI_AGAIN;
}

struct hostent *gethostbyname(const char *name) {
    (void)name;
    h_errno = TRY_AGAIN;
    return NULL;
}

int gethostbyname_r(const char *name, struct hostent *ret, char *buf, size_t buflen, struct hostent **result, int *h_errnop) {
    (void)name; (void)ret; (void)buf; (void)buflen;
    *result = NULL;
    if (h_errnop) *h_errnop = TRY_AGAIN;
    return EAGAIN;
}

int connect(int fd, const struct sockaddr *addr, socklen_t len) {
    static int (*real_connect)(int, const struct sockaddr *, socklen_t);
    if (addr && (addr->sa_family == AF_INET || addr->sa_family == AF_INET6)) {
        errno = ENETUNREACH;
        return -1;
    }
    if (!real_connect) real_connect = dlsym(RTLD_NEXT, "connect");
    return real_connect(fd, addr, len);
}
