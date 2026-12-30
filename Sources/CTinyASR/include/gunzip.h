#ifndef PARROT_GUNZIP_H
#define PARROT_GUNZIP_H
/* Expands a .gz file on disk without holding it in memory. Returns 0 on success. */
int parrot_gunzip(const char *in_path, const char *out_path);
#endif
