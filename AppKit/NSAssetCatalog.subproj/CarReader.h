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
*/

// Fork: lector de catálogos de recursos (Assets.car) en C puro, sin
// dependencias de AppKit, para poder probarlo en Linux contra car.py de
// mint-macos. Lo usa +[NSImage imageNamed:] cuando la imagen no está suelta.

#ifndef CARREADER_H
#define CARREADER_H

#include <stddef.h>
#include <stdint.h>

// Descompresor LZFSE (con o sin cabecera «bvx…»): escribe en dst y devuelve
// los bytes escritos, o 0 si falla. En Darling, compression_decode_buffer.
typedef size_t (*CarDecompressFunction)(uint8_t *dst, size_t dstSize,
                                        const uint8_t *src, size_t srcSize);

typedef struct CarCatalog CarCatalog;

// Los bytes no se copian: tienen que vivir mientras viva el catálogo.
CarCatalog *CarCatalogOpen(const uint8_t *bytes, size_t length, CarDecompressFunction decompress);
void CarCatalogClose(CarCatalog *catalog);

typedef struct {
    uint32_t width;
    uint32_t height;
    uint32_t scale;   // 1, 2 o 3
    uint8_t *rgba;    // RGBA de 8 bits, premultiplicado, sin relleno de fila
} CarImage;

// La imagen con ese nombre, en la escala pedida si existe (si no, la más
// cercana), en apariencia clara. Devuelve 0 si no hay o no se puede abrir.
int CarCatalogCopyImage(CarCatalog *catalog, const char *name, uint32_t scale, CarImage *out);
void CarImageFree(CarImage *image);

#endif
