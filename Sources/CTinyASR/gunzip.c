#include "gunzip.h"
#include <stdio.h>
#include <zlib.h>

int parrot_gunzip(const char *in_path, const char *out_path) {
    gzFile in = gzopen(in_path, "rb");
    if (!in) return -1;
    FILE *out = fopen(out_path, "wb");
    if (!out) { gzclose(in); return -2; }
    static _Thread_local char buf[1 << 16];
    int n, rc = 0;
    while ((n = gzread(in, buf, sizeof buf)) > 0)
        if (fwrite(buf, 1, (size_t)n, out) != (size_t)n) { rc = -3; break; }
    if (n < 0) rc = -4;
    if (gzclose(in) != Z_OK && rc == 0) rc = -5;
    if (fclose(out) != 0 && rc == 0) rc = -6;
    return rc;
}
