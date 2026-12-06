#ifndef BROTATO_STEX_TRANSCODER_H
#define BROTATO_STEX_TRANSCODER_H

#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef enum {
    BROTATO_STEX_OK_UNMODIFIED = 0,     // Already PNG / WebP / RGBA8 / ETC2 / iOS-compatible
    BROTATO_STEX_TRANSCODED_RGBA8 = 1,  // Desktop S3TC (DXT1/3/5/RGTC) decoded to RGBA8 GDST
    BROTATO_STEX_UNSUPPORTED_VRAM = 2,  // Unsupported desktop VRAM format (e.g. BC6H/BC7)
    BROTATO_STEX_NOT_STEX = 3,          // Not a valid Godot 3 GDST file
} BrotatoStexResult;

// Inspects a Godot 3 .stex file on disk. If it contains desktop S3TC/DXT/RGTC VRAM data,
// software-decodes mip level 0 to uncompressed RGBA8 GDST in-place so iOS GLES3 renders it cleanly.
BrotatoStexResult brotato_stex_sanitize_file(const char *path);

#ifdef __cplusplus
}
#endif

#endif // BROTATO_STEX_TRANSCODER_H
