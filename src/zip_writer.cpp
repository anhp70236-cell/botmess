#include "zip_writer.hpp"

#include <stdint.h>
#include <stdlib.h>
#include <string.h>
#include <zlib.h>

namespace {

struct ZipEntry {
    char *name;
    uint32_t crc32;
    uint32_t comp_size;
    uint32_t uncomp_size;
    uint32_t local_header_offset;
    uint16_t method;
};

void write_u16(FILE *f, uint16_t v) {
    uint8_t b[2] = {(uint8_t)(v & 0xFF), (uint8_t)((v >> 8) & 0xFF)};
    fwrite(b, 1, 2, f);
}

void write_u32(FILE *f, uint32_t v) {
    uint8_t b[4] = {
        (uint8_t)(v & 0xFF),
        (uint8_t)((v >> 8) & 0xFF),
        (uint8_t)((v >> 16) & 0xFF),
        (uint8_t)((v >> 24) & 0xFF)};
    fwrite(b, 1, 4, f);
}

} // namespace

void write_json_escaped(FILE *f, const char *s) {
    fputc('"', f);
    if (s) {
        for (const unsigned char *p = (const unsigned char *)s; *p; p++) {
            unsigned char c = *p;
            if (c == '"') fputs("\\\"", f);
            else if (c == '\\') fputs("\\\\", f);
            else if (c == '\n') fputs("\\n", f);
            else if (c == '\r') fputs("\\r", f);
            else if (c == '\t') fputs("\\t", f);
            else if (c >= 0x20 && c < 0x7F) fputc(c, f);
            else fprintf(f, "\\u%04x", c);
        }
    }
    fputc('"', f);
}

bool create_zip_from_files(const char *zip_path, const char **file_paths, const char **entry_names, int count) {
    if (!zip_path || !file_paths || !entry_names || count <= 0) return false;
    FILE *zf = fopen(zip_path, "wb");
    if (!zf) return false;

    ZipEntry *entries = (ZipEntry *)calloc((size_t)count, sizeof(ZipEntry));
    if (!entries) {
        fclose(zf);
        return false;
    }

    uint8_t *in_buf = (uint8_t *)malloc(65536);
    uint8_t *out_buf = (uint8_t *)malloc(65536);
    if (!in_buf || !out_buf) {
        free(in_buf);
        free(out_buf);
        free(entries);
        fclose(zf);
        return false;
    }

    for (int i = 0; i < count; i++) {
        FILE *sf = fopen(file_paths[i], "rb");
        if (!sf) continue;

        uint32_t local_off = (uint32_t)ftell(zf);
        uint16_t name_len = (uint16_t)strlen(entry_names[i]);
        entries[i].name = strdup(entry_names[i]);
        entries[i].local_header_offset = local_off;
        entries[i].method = 8; // Deflate

        write_u32(zf, 0x04034b50);
        write_u16(zf, 20);
        write_u16(zf, 0);
        write_u16(zf, 8);
        write_u16(zf, 0);
        write_u16(zf, 0);
        write_u32(zf, 0);
        write_u32(zf, 0);
        write_u32(zf, 0);
        write_u16(zf, name_len);
        write_u16(zf, 0);
        fwrite(entry_names[i], 1, name_len, zf);

        z_stream zs;
        memset(&zs, 0, sizeof(zs));
        if (deflateInit2(&zs, Z_DEFAULT_COMPRESSION, Z_DEFLATED, -MAX_WBITS, 8, Z_DEFAULT_STRATEGY) != Z_OK) {
            fclose(sf);
            continue;
        }

        uint32_t crc = (uint32_t)crc32(0L, Z_NULL, 0);
        uint32_t uncomp_total = 0;
        uint32_t comp_total = 0;

        while (true) {
            size_t n = fread(in_buf, 1, 65536, sf);
            if (n > 0) {
                crc = (uint32_t)crc32(crc, in_buf, (uInt)n);
                uncomp_total += (uint32_t)n;
            }
            int flush = feof(sf) ? Z_FINISH : Z_NO_FLUSH;
            zs.avail_in = (uInt)n;
            zs.next_in = in_buf;
            do {
                zs.avail_out = 65536;
                zs.next_out = out_buf;
                deflate(&zs, flush);
                size_t have = 65536 - zs.avail_out;
                if (have > 0) {
                    fwrite(out_buf, 1, have, zf);
                    comp_total += (uint32_t)have;
                }
            } while (zs.avail_out == 0);
            if (flush == Z_FINISH) break;
        }

        deflateEnd(&zs);
        fclose(sf);

        entries[i].crc32 = crc;
        entries[i].comp_size = comp_total;
        entries[i].uncomp_size = uncomp_total;

        long cur_end = ftell(zf);
        fseek(zf, (long)local_off + 14, SEEK_SET);
        write_u32(zf, crc);
        write_u32(zf, comp_total);
        write_u32(zf, uncomp_total);
        fseek(zf, cur_end, SEEK_SET);
    }

    uint32_t cd_offset = (uint32_t)ftell(zf);
    uint16_t valid_count = 0;
    for (int i = 0; i < count; i++) {
        if (!entries[i].name) continue;
        valid_count++;
        uint16_t name_len = (uint16_t)strlen(entries[i].name);
        write_u32(zf, 0x02014b50);
        write_u16(zf, 20);
        write_u16(zf, 20);
        write_u16(zf, 0);
        write_u16(zf, entries[i].method);
        write_u16(zf, 0);
        write_u16(zf, 0);
        write_u32(zf, entries[i].crc32);
        write_u32(zf, entries[i].comp_size);
        write_u32(zf, entries[i].uncomp_size);
        write_u16(zf, name_len);
        write_u16(zf, 0);
        write_u16(zf, 0);
        write_u16(zf, 0);
        write_u16(zf, 0);
        write_u32(zf, 0);
        write_u32(zf, entries[i].local_header_offset);
        fwrite(entries[i].name, 1, name_len, zf);
        free(entries[i].name);
    }
    uint32_t cd_size = (uint32_t)ftell(zf) - cd_offset;

    write_u32(zf, 0x06054b50);
    write_u16(zf, 0);
    write_u16(zf, 0);
    write_u16(zf, valid_count);
    write_u16(zf, valid_count);
    write_u32(zf, cd_size);
    write_u32(zf, cd_offset);
    write_u16(zf, 0);

    free(in_buf);
    free(out_buf);
    free(entries);
    fclose(zf);
    return valid_count > 0;
}
