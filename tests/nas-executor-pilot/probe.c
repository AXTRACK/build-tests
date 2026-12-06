#define _POSIX_C_SOURCE 200809L
#include <signal.h>
#include <stdio.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>

#ifndef PROBE_REVISION
#error Set PROBE_REVISION to the synthetic release marker
#endif

static void stop(int unused) { (void)unused; _exit(0); }

int main(int argc, char **argv) {
    if (argc != 2) return 64;
    if (strcmp(argv[1], "version") == 0) {
        return puts(PROBE_REVISION) == EOF;
    }
    if (strcmp(argv[1], "check") == 0) {
        struct stat expected, active;
        return stat("/probe", &expected) != 0 ||
               stat("/proc/1/exe", &active) != 0 ||
               expected.st_dev != active.st_dev || expected.st_ino != active.st_ino;
    }
    if (strcmp(argv[1], "serve") != 0) return 64;
    struct sigaction action = {0};
    action.sa_handler = stop;
    if (sigemptyset(&action.sa_mask) != 0 ||
        sigaction(SIGTERM, &action, NULL) != 0 ||
        sigaction(SIGINT, &action, NULL) != 0) return 70;
    if (puts(PROBE_REVISION) == EOF || fflush(stdout) == EOF) return 74;
    for (;;) pause();
}
