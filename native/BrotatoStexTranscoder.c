#include "BrotatoStexTranscoder.h"

#include <stdio.h>
#include <stdlib.h>
#include <string.h>

// Godot 3 StreamTexture (GDST) data_format bits (scene/resources/texture.cpp)
#define GDST_FORMAT_BIT_LOSSLESS   (1U << 20)
#define GDST_FORMAT_BIT_LOSSY      (1U << 21)
#define GDST_FORMAT_BIT_STREAM     (1U << 22)
#define GDST_FORMAT_BIT_HAS_MIPS   (1U << 23)
#define GDST_FORMAT_MASK_IMAGE     0x000FFFFFU

// Godot 3 Image::Format values (core/image.h)
#define GD3_FMT_RGBA8    5
#define GD3_FMT_DXT1     17
#define GD3_FMT_DXT3     18
#define GD3_FMT_DXT5     19
#define GD3_FMT_RGTC_R   20
#define GD3_FMT_RGTC_RG  21
#define GD3_FMT_BPTC_RGBA  22
#define GD3_FMT_BPTC_RGBF  23
#define GD3_FMT_BPTC_RGBFU 24

static uint16_t rd16(const uint8_t *p) {
    return (uint16_t)p[0] | ((uint16_t)p[1] << 8);
}

static uint32_t rd32(const uint8_t *p) {
    return (uint32_t)p[0] | ((uint32_t)p[1] << 8) | ((uint32_t)p[2] << 16) | ((uint32_t)p[3] << 24);
}

static void wr16(uint8_t *p, uint16_t v) {
    p[0] = (uint8_t)(v & 0xFF);
    p[1] = (uint8_t)((v >> 8) & 0xFF);
}

static void wr32(uint8_t *p, uint32_t v) {
    p[0] = (uint8_t)(v & 0xFF);
    p[1] = (uint8_t)((v >> 8) & 0xFF);
    p[2] = (uint8_t)((v >> 16) & 0xFF);
    p[3] = (uint8_t)((v >> 24) & 0xFF);
}

static void unpack_rgb565(uint16_t c, uint8_t *r, uint8_t *g, uint8_t *b) {
    uint8_t r5 = (uint8_t)((c >> 11) & 31);
    uint8_t g6 = (uint8_t)((c >> 5) & 63);
    uint8_t b5 = (uint8_t)(c & 31);
    *r = (uint8_t)((r5 << 3) | (r5 >> 2));
    *g = (uint8_t)((g6 << 2) | (g6 >> 4));
    *b = (uint8_t)((b5 << 3) | (b5 >> 2));
}

static void decode_dxt_color_block(const uint8_t *blk, uint8_t rgba[16][4], bool is_dxt1) {
    uint16_t c0 = rd16(blk + 0);
    uint16_t c1 = rd16(blk + 2);
    uint32_t bits = rd32(blk + 4);

    uint8_t pal[4][4];
    unpack_rgb565(c0, &pal[0][0], &pal[0][1], &pal[0][2]);
    pal[0][3] = 255;
    unpack_rgb565(c1, &pal[1][0], &pal[1][1], &pal[1][2]);
    pal[1][3] = 255;

    if (!is_dxt1 || c0 > c1) {
        for (int c = 0; c < 3; c++) {
            pal[2][c] = (uint8_t)((2 * pal[0][c] + pal[1][c] + 1) / 3);
            pal[3][c] = (uint8_t)((pal[0][c] + 2 * pal[1][c] + 1) / 3);
        }
        pal[2][3] = 255;
        pal[3][3] = 255;
    } else {
        for (int c = 0; c < 3; c++) {
            pal[2][c] = (uint8_t)((pal[0][c] + pal[1][c]) / 2);
            pal[3][c] = 0;
        }
        pal[2][3] = 255;
        pal[3][3] = 0;
    }

    for (int i = 0; i < 16; i++) {
        int idx = (int)((bits >> (2 * i)) & 3U);
        rgba[i][0] = pal[idx][0];
        rgba[i][1] = pal[idx][1];
        rgba[i][2] = pal[idx][2];
        rgba[i][3] = pal[idx][3];
    }
}

static void decode_bc4_channel(const uint8_t *blk, uint8_t out16[16]) {
    uint8_t a0 = blk[0];
    uint8_t a1 = blk[1];
    uint8_t lut[8];
    lut[0] = a0;
    lut[1] = a1;
    if (a0 > a1) {
        for (int i = 1; i <= 6; i++) {
            lut[i + 1] = (uint8_t)(((7 - i) * a0 + i * a1 + 3) / 7);
        }
    } else {
        for (int i = 1; i <= 4; i++) {
            lut[i + 1] = (uint8_t)(((5 - i) * a0 + i * a1 + 2) / 5);
        }
        lut[6] = 0;
        lut[7] = 255;
    }
    uint64_t bits = 0;
    for (int b = 0; b < 6; b++) {
        bits |= ((uint64_t)blk[2 + b]) << (8 * b);
    }
    for (int i = 0; i < 16; i++) {
        out16[i] = lut[(bits >> (3 * i)) & 7U];
    }
}

static bool decode_s3tc_to_rgba8(uint32_t fmt, int w, int h, const uint8_t *src, size_t src_len, uint8_t *dst) {
    int bx_cnt = (w + 3) / 4;
    int by_cnt = (h + 3) / 4;
    size_t bsz = (fmt == GD3_FMT_DXT1 || fmt == GD3_FMT_RGTC_R) ? 8 : 16;
    if ((size_t)bx_cnt * (size_t)by_cnt * bsz > src_len) return false;

    const uint8_t *p = src;
    for (int by = 0; by < by_cnt; by++) {
        for (int bx = 0; bx < bx_cnt; bx++) {
            uint8_t px[16][4];
            if (fmt == GD3_FMT_DXT1) {
                decode_dxt_color_block(p, px, true);
            } else if (fmt == GD3_FMT_DXT3) {
                decode_dxt_color_block(p + 8, px, false);
                for (int i = 0; i < 16; i++) {
                    uint8_t nib = (p[i / 2] >> ((i & 1) * 4)) & 0x0F;
                    px[i][3] = (uint8_t)((nib << 4) | nib);
                }
            } else if (fmt == GD3_FMT_DXT5) {
                uint8_t alpha[16];
                decode_bc4_channel(p, alpha);
                decode_dxt_color_block(p + 8, px, false);
                for (int i = 0; i < 16; i++) px[i][3] = alpha[i];
            } else if (fmt == GD3_FMT_RGTC_R) {
                uint8_t r[16];
                decode_bc4_channel(p, r);
                for (int i = 0; i < 16; i++) {
                    px[i][0] = r[i]; px[i][1] = r[i]; px[i][2] = r[i]; px[i][3] = 255;
                }
            } else if (fmt == GD3_FMT_RGTC_RG) {
                uint8_t r[16], g[16];
                decode_bc4_channel(p, r);
                decode_bc4_channel(p + 8, g);
                for (int i = 0; i < 16; i++) {
                    px[i][0] = r[i]; px[i][1] = g[i]; px[i][2] = 0; px[i][3] = 255;
                }
            } else {
                return false;
            }
            p += bsz;

            for (int ty = 0; ty < 4; ty++) {
                int y = by * 4 + ty;
                if (y >= h) continue;
                for (int tx = 0; tx < 4; tx++) {
                    int x = bx * 4 + tx;
                    if (x >= w) continue;
                    uint8_t *o = dst + ((size_t)y * (size_t)w + (size_t)x) * 4;
                    const uint8_t *s = px[ty * 4 + tx];
                    o[0] = s[0]; o[1] = s[1]; o[2] = s[2]; o[3] = s[3];
                }
            }
        }
    }
    return true;
}

BrotatoStexResult brotato_stex_sanitize_file(const char *path) {
    FILE *fp = fopen(path, "rb");
    if (!fp) return BROTATO_STEX_NOT_STEX;
    fseeko(fp, 0, SEEK_END);
    off_t fsz = ftello(fp);
    fseeko(fp, 0, SEEK_SET);
    if (fsz < 20) {
        fclose(fp);
        return BROTATO_STEX_NOT_STEX;
    }

    uint8_t *buf = (uint8_t *)malloc((size_t)fsz);
    if (!buf) {
        fclose(fp);
        return BROTATO_STEX_NOT_STEX;
    }
    if (fread(buf, 1, (size_t)fsz, fp) != (size_t)fsz) {
        free(buf);
        fclose(fp);
        return BROTATO_STEX_NOT_STEX;
    }
    fclose(fp);

    if (memcmp(buf, "GDST", 4) != 0) {
        free(buf);
        return BROTATO_STEX_NOT_STEX;
    }

    uint16_t tw = rd16(buf + 4);
    uint16_t lw = rd16(buf + 6);
    uint16_t th = rd16(buf + 8);
    uint16_t lh = rd16(buf + 10);
    uint32_t flags = rd32(buf + 12);
    uint32_t df = rd32(buf + 16);

    // Lossless PNG or WebP (lossy/lossless) -> already iOS native!
    if ((df & (GDST_FORMAT_BIT_LOSSLESS | GDST_FORMAT_BIT_LOSSY)) != 0) {
        free(buf);
        return BROTATO_STEX_OK_UNMODIFIED;
    }

    uint32_t img_fmt = df & GDST_FORMAT_MASK_IMAGE;
    if (img_fmt == GD3_FMT_BPTC_RGBA || img_fmt == GD3_FMT_BPTC_RGBF || img_fmt == GD3_FMT_BPTC_RGBFU) {
        free(buf);
        return BROTATO_STEX_UNSUPPORTED_VRAM;
    }
    if (img_fmt < GD3_FMT_DXT1 || img_fmt > GD3_FMT_RGTC_RG) {
        free(buf);
        return BROTATO_STEX_OK_UNMODIFIED;
    }

    int w = lw ? (int)lw : (int)tw;
    int h = lh ? (int)lh : (int)th;
    if (w <= 0 || h <= 0 || w > 8192 || h > 8192) {
        free(buf);
        return BROTATO_STEX_NOT_STEX;
    }

    size_t rgba_len = (size_t)w * (size_t)h * 4;
    uint8_t *rgba = (uint8_t *)malloc(rgba_len);
    if (!rgba) {
        free(buf);
        return BROTATO_STEX_NOT_STEX;
    }

    if (!decode_s3tc_to_rgba8(img_fmt, w, h, buf + 20, (size_t)fsz - 20, rgba)) {
        free(rgba);
        free(buf);
        return BROTATO_STEX_NOT_STEX;
    }

    // Rewrite as uncompressed RGBA8 GDST without mipmaps (clear FLAG_MIPMAPS bit 0x1 and HAS_MIPS bit)
    uint8_t out_hdr[20];
    memcpy(out_hdr, "GDST", 4);
    wr16(out_hdr + 4, (uint16_t)w);
    wr16(out_hdr + 6, 0);
    wr16(out_hdr + 8, (uint16_t)h);
    wr16(out_hdr + 10, 0);
    wr32(out_hdr + 12, flags & ~1U);
    uint32_t new_df = (df & ~GDST_FORMAT_MASK_IMAGE & ~GDST_FORMAT_BIT_HAS_MIPS & ~GDST_FORMAT_BIT_STREAM) | GD3_FMT_RGBA8;
    wr32(out_hdr + 16, new_df);

    FILE *out = fopen(path, "wb");
    if (!out) {
        free(rgba);
        free(buf);
        return BROTATO_STEX_NOT_STEX;
    }
    fwrite(out_hdr, 1, 20, out);
    fwrite(rgba, 1, rgba_len, out);
    fclose(out);

    free(rgba);
    free(buf);
    return BROTATO_STEX_TRANSCODED_RGBA8;
}
