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

#import "NSAssetCatalog.h"
#import "CarReader.h"

#import <AppKit/NSBitmapImageRep.h>
#import <AppKit/NSGraphics.h>
#import <AppKit/NSImage.h>
#include <compression.h>
#include <string.h>

static size_t decompressLZFSE(uint8_t *dst, size_t dstSize, const uint8_t *src, size_t srcSize) {
    return compression_decode_buffer(dst, dstSize, src, srcSize, NULL, COMPRESSION_LZFSE);
}

@implementation NSAssetCatalog {
    NSData *_data; // CarReader no copia los bytes
    CarCatalog *_catalog;
}

+ (NSAssetCatalog *) catalogForBundle: (NSBundle *) bundle {
    static NSMutableDictionary *catalogs = nil;
    NSString *path = [bundle pathForResource: @"Assets" ofType: @"car"];
    if (path == nil)
        return nil;

    @synchronized(self) {
        if (catalogs == nil)
            catalogs = [NSMutableDictionary new];
        id catalog = [catalogs objectForKey: path];
        if (catalog == nil) {
            catalog = [[[NSAssetCatalog alloc] initWithPath: path] autorelease];
            // NSNull: el archivo no se pudo abrir, no se vuelve a intentar.
            [catalogs setObject: catalog ? catalog : (id)[NSNull null]
                         forKey: path];
        }
        return catalog == [NSNull null] ? nil : catalog;
    }
}

- (instancetype) initWithPath: (NSString *) path {
    if ((self = [super init])) {
        _data = [[NSData alloc] initWithContentsOfFile: path
                                               options: NSDataReadingMappedIfSafe
                                                 error: NULL];
        if (_data != nil)
            _catalog = CarCatalogOpen([_data bytes], [_data length], decompressLZFSE);
        if (_catalog == NULL) {
            [self release];
            return nil;
        }
    }
    return self;
}

- (void) dealloc {
    CarCatalogClose(_catalog);
    [_data release];
    [super dealloc];
}

static NSBitmapImageRep *repFromCarImage(CarImage *image) {
    NSBitmapImageRep *rep = [[NSBitmapImageRep alloc]
            initWithBitmapDataPlanes: NULL
                          pixelsWide: image->width
                          pixelsHigh: image->height
                       bitsPerSample: 8
                     samplesPerPixel: 4
                            hasAlpha: YES
                            isPlanar: NO
                      colorSpaceName: NSDeviceRGBColorSpace
                        bitmapFormat: 0 // RGBA premultiplicado, como sale
                         bytesPerRow: image->width * 4
                        bitsPerPixel: 32];
    memcpy([rep bitmapData], image->rgba, (size_t) image->width * image->height * 4);
    [rep setSize: NSMakeSize((CGFloat) image->width / image->scale,
                             (CGFloat) image->height / image->scale)];
    return [rep autorelease];
}

- (NSImage *) imageNamed: (NSString *) name {
    const char *cName = [name UTF8String];
    NSImage *result = nil;
    uint32_t lastScale = 0;

    for (uint32_t scale = 1; scale <= 2; scale++) {
        CarImage image;
        if (!CarCatalogCopyImage(_catalog, cName, scale, &image))
            continue;
        // Si no hay 2x, CarReader devuelve la 1x otra vez: no se repite.
        if (image.scale != lastScale) {
            NSBitmapImageRep *rep = repFromCarImage(&image);
            if (result == nil)
                result = [[[NSImage alloc] initWithSize: [rep size]] autorelease];
            [result addRepresentation: rep];
            lastScale = image.scale;
        }
        CarImageFree(&image);
    }
    return result;
}

@end
