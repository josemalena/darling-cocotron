/*
 This file is part of Darling.

 Copyright (C) 2026 Darling developers

 Darling is free software: you can redistribute it and/or modify
 it under the terms of the GNU General Public License as published by
 the Free Software Foundation, either version 3 of the License, or
 (at your option) any later version.

 Darling is distributed in the hope that it will be useful,
 but WITHOUT ANY WARRANTY; without even the implied warranty of
 MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 GNU General Public License for more details.

 You should have received a copy of the GNU General Public License
 along with Darling.  If not, see <http://www.gnu.org/licenses/>.

 El decodificador deepmap2 de abajo es una traducción del de carfile-go
 (github.com/devcxm/carfile-go, codec/deepmap2/deepmap2.go, commit fd01818),
 a través de su traducción a Python en mint-macos (tema/iconos/deepmap2.py).
 Licencia del original (MIT):

    Copyright (c) 2026 devcxm

    Permission is hereby granted, free of charge, to any person obtaining a
    copy of this software and associated documentation files (the
    "Software"), to deal in the Software without restriction, including
    without limitation the rights to use, copy, modify, merge, publish,
    distribute, sublicense, and/or sell copies of the Software, and to permit
    persons to whom the Software is furnished to do so, subject to the
    following conditions:

    The above copyright notice and this permission notice shall be included
    in all copies or substantial portions of the Software.

    THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS
    OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF
    MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN
    NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM,
    DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR
    OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE
    USE OR OTHER DEALINGS IN THE SOFTWARE.
*/

// Un .car es un archivo BOM («BOMStore», big-endian) con árboles B:
// FACETKEYS (nombre → atributos, entre ellos el identificador) y RENDITIONS
// (atributos → bloque CSI). Cada bloque CSI («CTSI», little-endian) trae un
// encabezado de 184 bytes, una lista TLV y los datos. Un glifo chico suele
// ser un enlace (TLV 1010, «INLK») a un recorte de una hoja empaquetada
// (ZZZZPackedAsset). La lógica sigue tema/iconos/car.py de mint-macos.

#include "CarReader.h"

#include <stdlib.h>
#include <string.h>

enum {
    AttrAppearance = 7,
    AttrScale = 12,
    AttrIdentifier = 17,
};

enum {
    CompressorNone = 0,
    CompressorRLE = 1,
    CompressorLZFSE = 4,
    CompressorDeepmap2 = 11,
};

// --- Lectura segura -----------------------------------------------------------

typedef struct {
    const uint8_t *bytes;
    size_t length;
} CarSlice;

static int sliceHas(CarSlice s, size_t offset, size_t count) {
    return offset <= s.length && count <= s.length - offset;
}

static uint32_t be32(CarSlice s, size_t o) {
    if (!sliceHas(s, o, 4))
        return 0;
    const uint8_t *p = s.bytes + o;
    return ((uint32_t) p[0] << 24) | ((uint32_t) p[1] << 16) | ((uint32_t) p[2] << 8) | p[3];
}

static uint16_t be16(CarSlice s, size_t o) {
    if (!sliceHas(s, o, 2))
        return 0;
    return (uint16_t) ((s.bytes[o] << 8) | s.bytes[o + 1]);
}

static uint32_t le32(CarSlice s, size_t o) {
    if (!sliceHas(s, o, 4))
        return 0;
    const uint8_t *p = s.bytes + o;
    return (uint32_t) p[0] | ((uint32_t) p[1] << 8) | ((uint32_t) p[2] << 16) | ((uint32_t) p[3] << 24);
}

static uint16_t le16(CarSlice s, size_t o) {
    if (!sliceHas(s, o, 2))
        return 0;
    return (uint16_t) (s.bytes[o] | (s.bytes[o + 1] << 8));
}

static uint64_t le64(CarSlice s, size_t o) {
    return (uint64_t) le32(s, o) | ((uint64_t) le32(s, o + 4) << 32);
}

static CarSlice subslice(CarSlice s, size_t offset, size_t count) {
    CarSlice r = {NULL, 0};
    if (sliceHas(s, offset, count)) {
        r.bytes = s.bytes + offset;
        r.length = count;
    }
    return r;
}

static int sliceStartsWith(CarSlice s, const char *tag) {
    size_t n = strlen(tag);
    return s.length >= n && memcmp(s.bytes, tag, n) == 0;
}

// --- BOM ----------------------------------------------------------------------

typedef struct {
    uint16_t attribute;
    uint16_t value;
} CarPair;

typedef struct {
    CarPair pairs[24];
    int count;
    CarSlice csi;
} CarRendition;

typedef struct {
    char *name;
    uint16_t identifier;
} CarFacet;

struct CarCatalog {
    CarSlice file;
    CarDecompressFunction decompress;
    uint32_t blockCount;
    size_t blockTable;
    uint32_t keyFormat[24];
    int keyFormatCount;
    CarFacet *facets;
    int facetCount;
    CarRendition *renditions;
    int renditionCount;
};

static CarSlice bomBlock(CarCatalog *c, uint32_t index) {
    CarSlice none = {NULL, 0};
    if (index >= c->blockCount)
        return none;
    uint32_t offset = be32(c->file, c->blockTable + 4 + 8 * index);
    uint32_t length = be32(c->file, c->blockTable + 8 + 8 * index);
    return subslice(c->file, offset, length);
}

// El índice de bloque de una variable con nombre (KEYFORMAT, FACETKEYS…).
static int bomVariable(CarCatalog *c, size_t varTable, const char *name, uint32_t *index) {
    uint32_t count = be32(c->file, varTable);
    size_t p = varTable + 4;
    size_t nameLength = strlen(name);
    for (uint32_t i = 0; i < count; i++) {
        if (!sliceHas(c->file, p, 5))
            return 0;
        uint32_t block = be32(c->file, p);
        uint8_t length = c->file.bytes[p + 4];
        if (!sliceHas(c->file, p + 5, length))
            return 0;
        if (length == nameLength && memcmp(c->file.bytes + p + 5, name, length) == 0) {
            *index = block;
            return 1;
        }
        p += 5 + length;
    }
    return 0;
}

typedef void (*CarTreeVisitor)(CarCatalog *c, CarSlice key, CarSlice value, void *context);

// Recorre un árbol B en orden: baja por el primer hijo hasta la hoja y sigue
// la cadena de hojas.
static int bomTreeVisit(CarCatalog *c, uint32_t treeBlock, CarTreeVisitor visit, void *context) {
    CarSlice header = bomBlock(c, treeBlock);
    if (!sliceStartsWith(header, "tree"))
        return 0;
    uint32_t node = be32(header, 8);
    for (int depth = 0; depth < 64; depth++) {
        CarSlice p = bomBlock(c, node);
        if (p.length < 12)
            return 0;
        if (be16(p, 0))
            break;
        node = be32(p, 12);
    }
    for (int guard = 0; node != 0 && guard < 1000000; guard++) {
        CarSlice p = bomBlock(c, node);
        if (p.length < 12)
            return 0;
        uint16_t count = be16(p, 2);
        uint32_t next = be32(p, 4);
        for (uint16_t i = 0; i < count; i++) {
            uint32_t value = be32(p, 12 + 8 * i);
            uint32_t key = be32(p, 16 + 8 * i);
            visit(c, bomBlock(c, key), bomBlock(c, value), context);
        }
        node = next;
    }
    return 1;
}

static void visitFacet(CarCatalog *c, CarSlice key, CarSlice value, void *context) {
    uint16_t count = le16(value, 4);
    for (uint16_t i = 0; i < count; i++) {
        if (le16(value, 6 + 4 * i) != AttrIdentifier)
            continue;
        CarFacet *grown = realloc(c->facets, sizeof(CarFacet) * (c->facetCount + 1));
        if (grown == NULL)
            return;
        c->facets = grown;
        char *name = malloc(key.length + 1);
        if (name == NULL)
            return;
        memcpy(name, key.bytes, key.length);
        name[key.length] = '\0';
        c->facets[c->facetCount].name = name;
        c->facets[c->facetCount].identifier = le16(value, 8 + 4 * i);
        c->facetCount++;
        return;
    }
}

static void visitRendition(CarCatalog *c, CarSlice key, CarSlice value, void *context) {
    CarRendition *grown = realloc(c->renditions, sizeof(CarRendition) * (c->renditionCount + 1));
    if (grown == NULL)
        return;
    c->renditions = grown;
    CarRendition *r = &c->renditions[c->renditionCount];
    memset(r, 0, sizeof(*r));
    int n = (int) (key.length / 2);
    for (int i = 0; i < n && i < c->keyFormatCount && r->count < 24; i++) {
        r->pairs[r->count].attribute = (uint16_t) c->keyFormat[i];
        r->pairs[r->count].value = le16(key, 2 * i);
        r->count++;
    }
    r->csi = value;
    c->renditionCount++;
}

CarCatalog *CarCatalogOpen(const uint8_t *bytes, size_t length, CarDecompressFunction decompress) {
    CarSlice file = {bytes, length};
    if (!sliceStartsWith(file, "BOMStore"))
        return NULL;
    CarCatalog *c = calloc(1, sizeof(CarCatalog));
    if (c == NULL)
        return NULL;
    c->file = file;
    c->decompress = decompress;
    c->blockTable = be32(file, 16);
    size_t varTable = be32(file, 24);
    c->blockCount = be32(file, c->blockTable);

    uint32_t index;
    if (bomVariable(c, varTable, "KEYFORMAT", &index)) {
        CarSlice kf = bomBlock(c, index);
        uint32_t count = le32(kf, 8);
        for (uint32_t i = 0; i < count && i < 24; i++)
            c->keyFormat[c->keyFormatCount++] = le32(kf, 12 + 4 * i);
    }
    if (bomVariable(c, varTable, "FACETKEYS", &index))
        bomTreeVisit(c, index, visitFacet, NULL);
    if (bomVariable(c, varTable, "RENDITIONS", &index))
        bomTreeVisit(c, index, visitRendition, NULL);

    if (c->keyFormatCount == 0 || c->renditionCount == 0) {
        CarCatalogClose(c);
        return NULL;
    }
    return c;
}

void CarCatalogClose(CarCatalog *c) {
    if (c == NULL)
        return;
    for (int i = 0; i < c->facetCount; i++)
        free(c->facets[i].name);
    free(c->facets);
    free(c->renditions);
    free(c);
}

static uint16_t renditionAttribute(const CarRendition *r, uint16_t attribute) {
    for (int i = 0; i < r->count; i++)
        if (r->pairs[i].attribute == attribute)
            return r->pairs[i].value;
    return 0;
}

// --- Bloques CSI ------------------------------------------------------------------

typedef struct {
    uint32_t width, height, scale100;
    char format[5];      // «ARGB», «GA8», «PDF»… (al derecho)
    CarSlice data;
    int isLink;
    uint32_t linkX, linkY, linkW, linkH;
    CarPair linkKey[24];
    int linkKeyCount;
} CarCSI;

static int parseCSI(CarSlice b, CarCSI *out) {
    memset(out, 0, sizeof(*out));
    if (!sliceStartsWith(b, "ISTC") || b.length < 184)
        return 0;
    out->width = le32(b, 12);
    out->height = le32(b, 16);
    out->scale100 = le32(b, 20);
    // Las etiquetas de cuatro letras van al revés en disco.
    for (int i = 0; i < 4; i++)
        out->format[i] = (char) b.bytes[27 - i];
    for (int i = 3; i >= 0 && out->format[i] == ' '; i--)
        out->format[i] = '\0';
    uint32_t tlvLength = le32(b, 168);
    uint32_t dataLength = le32(b, 180);
    out->data = subslice(b, 184 + tlvLength, dataLength);

    size_t p = 184;
    while (p + 8 <= 184 + (size_t) tlvLength && sliceHas(b, p, 8)) {
        uint32_t type = le32(b, p);
        uint32_t n = le32(b, p + 4);
        CarSlice value = subslice(b, p + 8, n);
        if (type == 1010 && sliceStartsWith(value, "KLNI")) {
            out->isLink = 1;
            out->linkX = le32(value, 8);
            out->linkY = le32(value, 12);
            out->linkW = le32(value, 16);
            out->linkH = le32(value, 20);
            uint16_t keyLength = le16(value, 26);
            CarSlice key = subslice(value, 28, keyLength);
            for (size_t i = 2; i + 3 < key.length && out->linkKeyCount < 24; i += 4) {
                uint16_t attribute = le16(key, i);
                uint16_t v = le16(key, i + 2);
                if (attribute == 0)
                    continue;
                out->linkKey[out->linkKeyCount].attribute = attribute;
                out->linkKey[out->linkKeyCount].value = v;
                out->linkKeyCount++;
            }
        }
        if (n > b.length)
            break;
        p += 8 + n;
    }
    return 1;
}

// --- deepmap2 (compresión 11) -----------------------------------------------------

enum { DmRaw = 1, DmDefault = 2, DmLossless = 3, DmPalette = 4 };

typedef struct {
    int components, bytesPerComponent, hasAlpha;
} DmFormat;

static int dmFormat(int f, DmFormat *out) {
    switch (f) {
    case 1: *out = (DmFormat){1, 1, 0}; return 1;
    case 2: *out = (DmFormat){2, 1, 1}; return 1;
    case 3: *out = (DmFormat){3, 1, 0}; return 1;
    case 4: *out = (DmFormat){4, 1, 1}; return 1;
    }
    return 0; // el formato 20 (16 bits por canal) no hace falta aquí
}

// Un flujo LZFSE con cabecera bvx, o LZVN suelto, que se envuelve con la
// cabecera de bloque «bvxn» y el fin «bvx$» para que lo abra el decodificador.
static uint8_t *dmSegment(CarCatalog *c, CarSlice data, size_t expected, size_t *outLength) {
    size_t capacity = expected + 65536;
    uint8_t *out = malloc(capacity);
    if (out == NULL)
        return NULL;
    size_t n = 0;
    if (data.length >= 4 && memcmp(data.bytes, "bvx", 3) == 0) {
        n = c->decompress(out, capacity, data.bytes, data.length);
    } else if (expected > 0) {
        size_t wrappedLength = 12 + data.length + 4;
        uint8_t *wrapped = malloc(wrappedLength);
        if (wrapped != NULL) {
            memcpy(wrapped, "bvxn", 4);
            uint32_t raw = (uint32_t) expected, payload = (uint32_t) data.length;
            for (int i = 0; i < 4; i++) {
                wrapped[4 + i] = (uint8_t) (raw >> (8 * i));
                wrapped[8 + i] = (uint8_t) (payload >> (8 * i));
            }
            memcpy(wrapped + 12, data.bytes, data.length);
            memcpy(wrapped + 12 + data.length, "bvx$", 4);
            n = c->decompress(out, capacity, wrapped, wrappedLength);
            free(wrapped);
            if (n > expected)
                n = expected;
        }
    }
    if (n == 0) {
        free(out);
        return NULL;
    }
    *outLength = n;
    return out;
}

static int16_t i16(int32_t v) {
    return (int16_t) (uint16_t) (v & 0xFFFF);
}

static void dmUnpredict(int32_t *row, const int32_t *prev, int n, int predictor) {
    switch (predictor) {
    case 1:
        for (int k = 0; k < 3; k++)
            row[k] = i16(row[k] + prev[k]);
        for (int i = 3; i < n; i += 3) {
            int32_t left = row[i - 3], up = prev[i], upLeft = prev[i - 3];
            int fromUp = abs(up - upLeft) > abs(left - upLeft);
            for (int k = 0; k < 3; k++) {
                int32_t p = fromUp ? prev[i + k] : row[i - 3 + k];
                row[i + k] = i16(row[i + k] + p);
            }
        }
        break;
    case 2:
        for (int i = 3; i < n; i++)
            row[i] = i16(row[i] + row[i - 3]);
        break;
    case 3:
        for (int i = 0; i < n; i++)
            row[i] = i16(row[i] + prev[i]);
        break;
    case 4:
        for (int k = 0; k < 3; k++)
            row[k] = i16(row[k] + prev[k]);
        for (int i = 3; i < n; i++) {
            int32_t s = row[i - 3] + prev[i] + 1;
            if (s < 0)
                s += 1;
            row[i] = i16(row[i] + (s >> 1));
        }
        break;
    }
}

// La división de Python con int() trunca hacia cero, igual que C.
static uint8_t *dmDefaultPixels(const uint8_t *src, size_t srcLength, int width, int height,
                                DmFormat f) {
    int n = width * height;
    int r = f.hasAlpha ? f.components - 1 : f.components;
    int alphaCount = f.hasAlpha ? n : 0;
    size_t needed = (size_t) alphaCount + height + 2 * (size_t) r * n;
    if (srcLength < needed || srcLength - needed >= 16)
        return NULL;
    const uint8_t *alpha = src;
    const uint8_t *pred = src + alphaCount;
    const uint8_t *high = pred + height;
    const uint8_t *low = high + (size_t) r * n;
    int bpp = f.components;
    uint8_t *out = calloc((size_t) n * bpp, 1);
    int32_t *row = calloc((size_t) width * 3, sizeof(int32_t));
    int32_t *prev = calloc((size_t) width * 3, sizeof(int32_t));
    if (out == NULL || row == NULL || prev == NULL) {
        free(out);
        free(row);
        free(prev);
        return NULL;
    }
    for (int y = 0; y < height; y++) {
        memset(row, 0, sizeof(int32_t) * width * 3);
        size_t base = (size_t) y * width * r;
        for (int x = 0; x < width; x++)
            for (int k = 0; k < r; k++) {
                size_t i = base + (size_t) x * r + k;
                int32_t code = low[i] | (high[i] << 8);
                int32_t v = code >> 1;
                row[x * 3 + k] = (code & 1) ? -v : v;
            }
        dmUnpredict(row, prev, width * 3, pred[y]);
        for (int x = 0; x < width; x++) {
            size_t d = ((size_t) y * width + x) * bpp;
            if (r == 1) {
                out[d] = (uint8_t) (row[x * 3] & 0xFF);
                if (f.hasAlpha)
                    out[d + 1] = alpha[y * width + x];
                continue;
            }
            int32_t Y = row[x * 3];
            int32_t co = i16(row[x * 3 + 1] * 2);
            int32_t cg = i16(row[x * 3 + 2] * 2);
            int32_t t = i16(Y - cg / 2);
            int32_t g = i16(t + cg);
            int32_t bl = i16(t - co / 2);
            int32_t rd = i16(bl + co);
            out[d] = (uint8_t) (rd & 0xFF);
            out[d + 1] = (uint8_t) (g & 0xFF);
            out[d + 2] = (uint8_t) (bl & 0xFF);
            if (f.hasAlpha)
                out[d + 3] = alpha[y * width + x];
        }
        int32_t *swap = prev;
        prev = row;
        row = swap;
    }
    free(row);
    free(prev);
    return out;
}

static int dmDefaultRows(size_t n, int width, DmFormat f) {
    int r = f.hasAlpha ? f.components - 1 : f.components;
    size_t perRow = (f.hasAlpha ? (size_t) width : 0) + 1 + 2 * (size_t) r * width;
    size_t rows = n / perRow;
    if (rows == 0 || n - rows * perRow >= 16)
        return 0;
    return (int) rows;
}

typedef struct {
    int width, height, format;
    uint8_t *pixels; // empaquetados: BGRA (formato 4) o gris y alfa (2)
} DmImage;

static int dmDecode(CarCatalog *c, CarSlice src, DmImage *out);

static int dmKCBC(CarCatalog *c, CarSlice src, DmImage *out) {
    size_t p = 0;
    int width = 0, format = 0, rows = 0;
    uint8_t *pixels = NULL;
    size_t total = 0;
    while (p < src.length) {
        CarSlice part = subslice(src, p, src.length - p);
        if (!sliceStartsWith(part, "KCBC"))
            goto fail;
        uint32_t partRows = le32(src, p + 12);
        uint32_t length = le32(src, p + 16);
        DmImage piece;
        if (!dmDecode(c, subslice(src, p + 20, length), &piece))
            goto fail;
        if ((uint32_t) piece.height != partRows || (width && (piece.width != width || piece.format != format))) {
            free(piece.pixels);
            goto fail;
        }
        DmFormat f;
        dmFormat(piece.format, &f);
        size_t bytes = (size_t) piece.width * piece.height * f.components * f.bytesPerComponent;
        uint8_t *grown = realloc(pixels, total + bytes);
        if (grown == NULL) {
            free(piece.pixels);
            goto fail;
        }
        pixels = grown;
        memcpy(pixels + total, piece.pixels, bytes);
        free(piece.pixels);
        total += bytes;
        width = piece.width;
        format = piece.format;
        rows += piece.height;
        p += 20 + length;
    }
    out->width = width;
    out->height = rows;
    out->format = format;
    out->pixels = pixels;
    return pixels != NULL;
fail:
    free(pixels);
    return 0;
}

static int dmDecode(CarCatalog *c, CarSlice src, DmImage *out) {
    memset(out, 0, sizeof(*out));
    if (sliceStartsWith(src, "KCBC"))
        return dmKCBC(c, src, out);
    if (src.length < 28 || le32(src, 0) != 1)
        return 0;
    uint64_t length = le64(src, 8);
    if (length > src.length - 16)
        return 0;
    size_t end = 16 + (size_t) length;
    CarSlice blob = subslice(src, 16, 4);
    if (!sliceStartsWith(blob, "dmp2"))
        return 0;
    int method = src.bytes[20], version = src.bytes[21], format = src.bytes[23];
    DmFormat f;
    if (!dmFormat(format, &f) || version != 1)
        return 0;
    int width = le16(src, 24), height = le16(src, 26);
    if (width == 0 || height == 0)
        return 0;
    size_t pixelBytes = (size_t) width * height * f.components * f.bytesPerComponent;
    out->width = width;
    out->format = format;

    if (method == DmRaw) {
        if (end - 28 != pixelBytes)
            return 0;
        out->pixels = malloc(pixelBytes);
        if (out->pixels == NULL)
            return 0;
        memcpy(out->pixels, src.bytes + 28, pixelBytes);
        out->height = height;
        return 1;
    }
    if (end < 32)
        return 0;
    uint32_t descriptor = le32(src, 28);
    CarSlice payload = subslice(src, 32, end - 32);

    if (method == DmDefault || method == DmLossless) {
        size_t rest = 0, chunk = descriptor, total = 0;
        int rows = 0;
        uint8_t *pixels = NULL;
        int r = f.hasAlpha ? f.components - 1 : f.components;
        size_t defaultBytes = (((size_t) (f.hasAlpha ? width * height : 0) + height +
                                2 * (size_t) r * width * height) + 15) & ~(size_t) 15;
        for (;;) {
            if (chunk == 0 || !sliceHas(payload, rest, chunk))
                goto failSegments;
            size_t decodedLength;
            size_t expected = method == DmDefault ? defaultBytes : pixelBytes - total;
            uint8_t *decoded = dmSegment(c, subslice(payload, rest, chunk), expected, &decodedLength);
            if (decoded == NULL)
                goto failSegments;
            uint8_t *piece = decoded;
            size_t pieceBytes = decodedLength;
            int pieceRows = 0;
            if (method == DmDefault) {
                pieceRows = dmDefaultRows(decodedLength, width, f);
                piece = pieceRows ? dmDefaultPixels(decoded, decodedLength, width, pieceRows, f) : NULL;
                free(decoded);
                if (piece == NULL)
                    goto failSegments;
                pieceBytes = (size_t) width * pieceRows * f.components;
            }
            uint8_t *grown = realloc(pixels, total + pieceBytes);
            if (grown == NULL) {
                free(piece);
                goto failSegments;
            }
            pixels = grown;
            memcpy(pixels + total, piece, pieceBytes);
            free(piece);
            total += pieceBytes;
            rows += pieceRows;
            rest += chunk;
            if (rest >= payload.length)
                break;
            chunk = le32(payload, rest);
            rest += 4;
        }
        if (method == DmLossless) {
            size_t rowBytes = (size_t) width * f.components * f.bytesPerComponent;
            if (total % rowBytes)
                goto failSegments;
            rows = (int) (total / rowBytes);
        }
        out->pixels = pixels;
        out->height = rows;
        return 1;
    failSegments:
        free(pixels);
        return 0;
    }

    if (method == DmPalette) {
        uint32_t colors = descriptor & 0xFFFF, paletteComponents = descriptor >> 16;
        if (colors == 0 || colors > 256 || paletteComponents == 0 || (int) paletteComponents > f.components)
            return 0;
        size_t step = (size_t) f.components * f.bytesPerComponent;
        size_t paletteBytes = colors * step;
        uint32_t codedLength = le32(payload, paletteBytes);
        CarSlice coded = subslice(payload, paletteBytes + 4, codedLength);
        size_t n = (size_t) width * height;
        int separate = f.components - (int) paletteComponents;
        size_t planes = n * separate * f.bytesPerComponent;
        size_t decodedLength;
        uint8_t *decoded = dmSegment(c, coded, planes + n, &decodedLength);
        if (decoded == NULL || decodedLength != planes + n) {
            free(decoded);
            return 0;
        }
        uint8_t *pixels = malloc(n * step);
        if (pixels == NULL || !sliceHas(payload, 0, paletteBytes)) {
            free(decoded);
            free(pixels);
            return 0;
        }
        const uint8_t *palette = payload.bytes;
        const uint8_t *indices = decoded + planes;
        for (size_t i = 0; i < n; i++) {
            if (indices[i] >= colors) {
                free(decoded);
                free(pixels);
                return 0;
            }
            memcpy(pixels + i * step, palette + indices[i] * step, step);
            for (int k = 0; k < separate; k++) {
                size_t o = (size_t) k * n * f.bytesPerComponent + i * f.bytesPerComponent;
                size_t d = i * step + (paletteComponents + k) * f.bytesPerComponent;
                memcpy(pixels + d, decoded + o, f.bytesPerComponent);
            }
        }
        free(decoded);
        out->pixels = pixels;
        out->height = height;
        return 1;
    }
    return 0;
}

// --- De datos a RGBA --------------------------------------------------------

// Los píxeles empaquetados (BGRA o gris y alfa, premultiplicados) a RGBA.
static uint8_t *toRGBA(const uint8_t *src, uint32_t width, uint32_t height, size_t rowBytes, int gray) {
    uint8_t *out = malloc((size_t) width * height * 4);
    if (out == NULL)
        return NULL;
    for (uint32_t y = 0; y < height; y++) {
        const uint8_t *s = src + y * rowBytes;
        uint8_t *d = out + (size_t) y * width * 4;
        for (uint32_t x = 0; x < width; x++) {
            if (gray) {
                d[4 * x] = d[4 * x + 1] = d[4 * x + 2] = s[2 * x];
                d[4 * x + 3] = s[2 * x + 1];
            } else {
                d[4 * x] = s[4 * x + 2];
                d[4 * x + 1] = s[4 * x + 1];
                d[4 * x + 2] = s[4 * x];
                d[4 * x + 3] = s[4 * x + 3];
            }
        }
    }
    return out;
}

static uint8_t *rleDecode(CarSlice body, int bpp, uint32_t *width, uint32_t *height) {
    *width = le32(body, 4);
    *height = le32(body, 8);
    size_t rowBytes = (size_t) *width * bpp;
    uint8_t *out = malloc(rowBytes * *height);
    if (out == NULL)
        return NULL;
    for (uint32_t y = 0; y < *height; y++) {
        size_t p = le32(body, 12 + 4 * y), filled = 0;
        uint8_t *row = out + y * rowBytes;
        while (filled < rowBytes) {
            if (!sliceHas(body, p, 4))
                goto fail;
            uint32_t header = le32(body, p);
            size_t n = header & 0x7FFFFFFF;
            if (n * bpp > rowBytes - filled)
                goto fail;
            if (header & 0x80000000) {
                if (!sliceHas(body, p + 4, bpp))
                    goto fail;
                for (size_t i = 0; i < n; i++)
                    memcpy(row + filled + i * bpp, body.bytes + p + 4, bpp);
                p += 4 + bpp;
            } else {
                if (!sliceHas(body, p + 4, n * bpp))
                    goto fail;
                memcpy(row + filled, body.bytes + p + 4, n * bpp);
                p += 4 + n * bpp;
            }
            filled += n * bpp;
        }
    }
    return out;
fail:
    free(out);
    return NULL;
}

// Abre una imagen suelta (no enlace) a RGBA.
static uint8_t *decodeCSI(CarCatalog *c, const CarCSI *csi, uint32_t *width, uint32_t *height) {
    int gray = strcmp(csi->format, "GA8") == 0;
    if (!gray && strcmp(csi->format, "ARGB") != 0)
        return NULL;
    int channels = gray ? 2 : 4;
    CarSlice d = csi->data;
    if (!sliceStartsWith(d, "MLEC"))
        return NULL;
    uint32_t compressor = le32(d, 8);
    CarSlice body = subslice(d, 16, d.length - 16);
    *width = csi->width;
    *height = csi->height;

    if (compressor == CompressorDeepmap2) {
        DmImage image;
        if (!dmDecode(c, body, &image))
            return NULL;
        uint8_t *rgba = NULL;
        if ((uint32_t) image.width == csi->width && (uint32_t) image.height == csi->height &&
            image.format == (gray ? 2 : 4))
            rgba = toRGBA(image.pixels, image.width, image.height, (size_t) image.width * channels, gray);
        free(image.pixels);
        return rgba;
    }

    size_t expected = (size_t) csi->width * csi->height * channels;
    size_t paddedRow = ((size_t) csi->width * channels + 63) / 64 * 64;
    uint8_t *raw = NULL;
    size_t rawLength = 0;
    CarSlice stream = subslice(body, 0, le32(d, 12));
    if (sliceStartsWith(body, "KCBC")) {
        // En trozos: cada KCBC trae (0, 0, filas, largo) y su propio flujo,
        // con las filas rellenadas a múltiplos de 64 bytes.
        size_t p = 0;
        while (sliceStartsWith(subslice(body, p, body.length - p), "KCBC")) {
            uint32_t rows = le32(body, p + 12), length = le32(body, p + 16);
            CarSlice chunk = subslice(body, p + 20, length);
            size_t room = (size_t) rows * paddedRow + 4096;
            uint8_t *grown = realloc(raw, rawLength + room);
            if (grown == NULL || chunk.bytes == NULL)
                break;
            raw = grown;
            size_t n = 0;
            if (compressor == CompressorNone && chunk.length <= room) {
                memcpy(raw + rawLength, chunk.bytes, chunk.length);
                n = chunk.length;
            } else if (compressor == CompressorLZFSE) {
                n = c->decompress(raw + rawLength, room, chunk.bytes, chunk.length);
            }
            if (n == 0)
                break;
            rawLength += n;
            p += 20 + length;
        }
    } else if (compressor == CompressorNone) {
        raw = malloc(stream.length);
        if (raw != NULL)
            memcpy(raw, stream.bytes, stream.length);
        rawLength = stream.length;
    } else if (compressor == CompressorLZFSE) {
        size_t capacity = paddedRow * csi->height + 4096;
        raw = malloc(capacity);
        if (raw != NULL)
            rawLength = c->decompress(raw, capacity, stream.bytes, stream.length);
    } else if (compressor == CompressorRLE) {
        uint32_t w, h;
        raw = rleDecode(stream, channels, &w, &h);
        rawLength = raw ? (size_t) w * h * channels : 0;
    }
    if (raw == NULL || rawLength < expected) {
        free(raw);
        return NULL;
    }
    size_t rowBytes = rawLength % csi->height == 0 ? rawLength / csi->height : (size_t) csi->width * channels;
    uint8_t *rgba = toRGBA(raw, csi->width, csi->height, rowBytes, gray);
    free(raw);
    return rgba;
}

static int keyMatches(const CarRendition *r, const CarPair *key, int count) {
    // La clave de la hoja: todos sus atributos distintos de cero, y nada más.
    int nonZero = 0;
    for (int i = 0; i < r->count; i++)
        if (r->pairs[i].value != 0)
            nonZero++;
    if (nonZero != count)
        return 0;
    for (int i = 0; i < count; i++)
        if (renditionAttribute(r, key[i].attribute) != key[i].value)
            return 0;
    return 1;
}

int CarCatalogCopyImage(CarCatalog *c, const char *name, uint32_t scale, CarImage *out) {
    memset(out, 0, sizeof(*out));
    if (c == NULL || name == NULL)
        return 0;
    int identifier = -1;
    for (int i = 0; i < c->facetCount; i++)
        if (strcmp(c->facets[i].name, name) == 0) {
            identifier = c->facets[i].identifier;
            break;
        }
    if (identifier < 0)
        return 0;

    // La rendición en apariencia clara con la escala más parecida a la pedida.
    const CarRendition *best = NULL;
    CarCSI bestCSI;
    int bestDistance = 1 << 30;
    for (int i = 0; i < c->renditionCount; i++) {
        const CarRendition *r = &c->renditions[i];
        if (renditionAttribute(r, AttrIdentifier) != identifier ||
            renditionAttribute(r, AttrAppearance) != 0)
            continue;
        CarCSI csi;
        if (!parseCSI(r->csi, &csi))
            continue;
        if (strcmp(csi.format, "ARGB") != 0 && strcmp(csi.format, "GA8") != 0)
            continue;
        int s = renditionAttribute(r, AttrScale);
        if (s == 0)
            s = (int) (csi.scale100 / 100);
        int distance = abs(s - (int) scale) * 2 + (s < (int) scale);
        if (distance < bestDistance) {
            best = r;
            bestCSI = csi;
            bestDistance = distance;
        }
    }
    if (best == NULL)
        return 0;

    uint32_t width = 0, height = 0;
    uint8_t *rgba = NULL;
    if (bestCSI.isLink) {
        for (int i = 0; i < c->renditionCount && rgba == NULL; i++) {
            const CarRendition *sheet = &c->renditions[i];
            if (!keyMatches(sheet, bestCSI.linkKey, bestCSI.linkKeyCount))
                continue;
            CarCSI sheetCSI;
            uint32_t sw, sh;
            if (!parseCSI(sheet->csi, &sheetCSI))
                continue;
            uint8_t *whole = decodeCSI(c, &sheetCSI, &sw, &sh);
            if (whole == NULL)
                continue;
            uint32_t x = bestCSI.linkX, w = bestCSI.linkW, h = bestCSI.linkH;
            // Coordenadas de CoreGraphics: el origen va abajo a la izquierda.
            if (x + w <= sw && bestCSI.linkY + h <= sh) {
                uint32_t y = sh - bestCSI.linkY - h;
                rgba = malloc((size_t) w * h * 4);
                if (rgba != NULL)
                    for (uint32_t row = 0; row < h; row++)
                        memcpy(rgba + (size_t) row * w * 4, whole + ((size_t) (y + row) * sw + x) * 4, (size_t) w * 4);
                width = w;
                height = h;
            }
            free(whole);
        }
    } else {
        rgba = decodeCSI(c, &bestCSI, &width, &height);
    }
    if (rgba == NULL)
        return 0;
    out->width = width;
    out->height = height;
    out->scale = bestCSI.scale100 >= 100 ? bestCSI.scale100 / 100 : 1;
    out->rgba = rgba;
    return 1;
}

void CarImageFree(CarImage *image) {
    if (image != NULL) {
        free(image->rgba);
        image->rgba = NULL;
    }
}
