/* kindlefs.c: la memoria utente del Kindle nell'emulatore (KINDLEFS=1 in emu-iso.sh).
 * Sul Kindle un file aperto smette di leggersi appena un altro ne prende il nome o
 * viene cancellato («read error: No such file or directory», registro di un
 * Colorsoft, 26/12/2026); su Linux chi lo ha aperto continua a leggerlo. Qui fread
 * fallisce nello stesso modo. Caricata con LD_PRELOAD solo nel processo di KOReader.
 * gcc -shared -fPIC -o kindlefs.so kindlefs.c -ldl
 */
#define _GNU_SOURCE
#include <dlfcn.h>
#include <fcntl.h>
#include <stdio.h>
#include <string.h>
#include <unistd.h>

size_t fread(void *ptr, size_t size, size_t n, FILE *f) {
    static size_t (*real_fread)(void *, size_t, size_t, FILE *);
    static const char gone[] = " (deleted)";
    char link[64], path[4096];
    int fd = fileno(f);
    if (!real_fread) real_fread = dlsym(RTLD_NEXT, "fread");
    snprintf(link, sizeof link, "/proc/self/fd/%d", fd);
    ssize_t len = readlink(link, path, sizeof path);
    if (len >= (ssize_t)sizeof gone && !memcmp(path + len - (sizeof gone - 1), gone, sizeof gone - 1)
        && path[0] == '/' && memmem(path, len, ".cbz", 4)) {
        int bad = open("/dev/null", O_WRONLY); /* a descriptor that cannot be read */
        if (bad >= 0) { dup2(bad, fd); close(bad); }
    }
    return real_fread(ptr, size, n, f);
}
