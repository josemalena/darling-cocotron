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

// El formato, tal como lo lee herramientas/visor-nib/nib.py de mint-macos:
//
//   «NIBArchive», dos u32 (versiones) y ocho u32: cantidad y posición de las
//   tablas de objetos, claves, valores y clases.
//   Enteros de largo variable: 7 bits por byte, el menos significativo
//   primero; el byte con el bit alto encendido es el ÚLTIMO.
//   Clave:  largo, bytes UTF-8.
//   Clase:  largo, cantidad de u32 extra, los u32 extra, nombre (con \0).
//   Valor:  índice de clave, tipo (1 byte) y el dato:
//           0-3 entero de 1/2/4/8 bytes con signo, 4/5 verdadero/falso,
//           6 float, 7 double, 8 largo + bytes, 9 nil, 10 u32 (un objeto).
//   Objeto: índice de clase, primer valor, cantidad de valores.
//   Los elementos de un arreglo o un diccionario van con la clave
//   UINibEncoderEmptyKey, en orden (en un diccionario, clave y valor
//   alternados).
//
// La conversión es la misma de nib.py, con dos diferencias que pide
// NSKeyedUnarchiver: $objects[0] es «$null» (el UID 0 es nil), así que cada
// objeto se corre un lugar; y los NSString se guardan como cadenas del plist.

#import "NSNibArchive.h"
#import <CoreFoundation/CoreFoundation.h>
#import <Foundation/Foundation.h>
#include <stdint.h>
#include <string.h>

// De CoreFoundation (CFBinaryPList.c); no está en sus headers públicos.
typedef const struct __CFKeyedArchiverUID *CFKeyedArchiverUIDRef;
extern CFKeyedArchiverUIDRef _CFKeyedArchiverUIDCreate(CFAllocatorRef allocator, uint32_t value);

static const char NSNibArchiveSignature[] = "NIBArchive";
static NSString *const NSNibArchiveEmptyKey = @"UINibEncoderEmptyKey";

enum {
    NSNibArchiveValueInt8 = 0,
    NSNibArchiveValueInt16 = 1,
    NSNibArchiveValueInt32 = 2,
    NSNibArchiveValueInt64 = 3,
    NSNibArchiveValueTrue = 4,
    NSNibArchiveValueFalse = 5,
    NSNibArchiveValueFloat = 6,
    NSNibArchiveValueDouble = 7,
    NSNibArchiveValueData = 8,
    NSNibArchiveValueNil = 9,
    NSNibArchiveValueObject = 10,
};

typedef struct {
    const uint8_t *bytes;
    size_t length;
    size_t offset;
    BOOL failed;
} NSNibArchiveReader;

static BOOL readerHas(NSNibArchiveReader *r, size_t count) {
    if (r->failed || r->offset > r->length || count > r->length - r->offset) {
        r->failed = YES;
        return NO;
    }
    return YES;
}

static uint64_t readVarInt(NSNibArchiveReader *r) {
    uint64_t value = 0;
    unsigned shift = 0;
    for (;;) {
        if (!readerHas(r, 1) || shift > 63)
            return r->failed = YES, 0;
        uint8_t byte = r->bytes[r->offset++];
        value |= (uint64_t) (byte & 0x7f) << shift;
        shift += 7;
        if (byte & 0x80)
            return value;
    }
}

static uint32_t readUInt32At(NSNibArchiveReader *r, size_t offset) {
    if (offset > r->length || r->length - offset < 4) {
        r->failed = YES;
        return 0;
    }
    uint32_t value;
    memcpy(&value, r->bytes + offset, 4);
    return CFSwapInt32LittleToHost(value);
}

static int64_t readSignedLittle(NSNibArchiveReader *r, size_t size) {
    if (!readerHas(r, size))
        return 0;
    uint64_t value = 0;
    for (size_t i = 0; i < size; i++)
        value |= (uint64_t) r->bytes[r->offset + i] << (8 * i);
    r->offset += size;
    // Extender el signo desde el ancho leído.
    unsigned bits = (unsigned) size * 8;
    if (bits < 64 && (value & ((uint64_t) 1 << (bits - 1))))
        value |= ~(uint64_t) 0 << bits;
    return (int64_t) value;
}

static NSString *readString(NSNibArchiveReader *r, size_t length) {
    if (!readerHas(r, length))
        return nil;
    const char *start = (const char *) r->bytes + r->offset;
    size_t used = length;
    while (used > 0 && start[used - 1] == '\0')
        used--;
    r->offset += length;
    NSString *result = [[[NSString alloc] initWithBytes: start
                                                 length: used
                                               encoding: NSUTF8StringEncoding] autorelease];
    return result != nil ? result : @"";
}

static id makeUID(uint32_t value) {
    return [(id) _CFKeyedArchiverUIDCreate(kCFAllocatorDefault, value) autorelease];
}

BOOL NSNibArchiveIsArchive(NSData *data) {
    size_t length = sizeof(NSNibArchiveSignature) - 1;
    return [data length] >= length &&
           memcmp([data bytes], NSNibArchiveSignature, length) == 0;
}

static BOOL isStringClass(NSString *name) {
    return [name isEqualToString: @"NSString"] ||
           [name isEqualToString: @"NSMutableString"];
}

NSData *NSNibArchiveCreateKeyedArchiveData(NSData *data) {
    if (!NSNibArchiveIsArchive(data))
        return nil;

    NSNibArchiveReader reader = {[data bytes], [data length], 0, NO};
    NSNibArchiveReader *r = &reader;

    uint32_t objectCount = readUInt32At(r, 18);
    uint32_t objectOffset = readUInt32At(r, 22);
    uint32_t keyCount = readUInt32At(r, 26);
    uint32_t keyOffset = readUInt32At(r, 30);
    uint32_t valueCount = readUInt32At(r, 34);
    uint32_t valueOffset = readUInt32At(r, 38);
    uint32_t classCount = readUInt32At(r, 42);
    uint32_t classOffset = readUInt32At(r, 46);
    if (r->failed)
        return nil;

    // Claves.
    NSMutableArray *keys = [NSMutableArray arrayWithCapacity: keyCount];
    r->offset = keyOffset;
    for (uint32_t i = 0; i < keyCount && !r->failed; i++) {
        NSString *key = readString(r, (size_t) readVarInt(r));
        [keys addObject: key != nil ? key : @""];
    }

    // Clases.
    NSMutableArray *classes = [NSMutableArray arrayWithCapacity: classCount];
    r->offset = classOffset;
    for (uint32_t i = 0; i < classCount && !r->failed; i++) {
        size_t length = (size_t) readVarInt(r);
        uint64_t extra = readVarInt(r);
        if (extra > r->length / 4) {
            r->failed = YES;
            break;
        }
        if (readerHas(r, 4 * extra))
            r->offset += 4 * extra;
        NSString *name = readString(r, length);
        [classes addObject: name != nil ? name : @"NSObject"];
    }

    // Valores: pares (índice de clave, valor). Un valor nil queda como NSNull,
    // y una referencia a objeto como el número del objeto envuelto en NSValue.
    NSMutableArray *valueKeys = [NSMutableArray arrayWithCapacity: valueCount];
    NSMutableArray *values = [NSMutableArray arrayWithCapacity: valueCount];
    r->offset = valueOffset;
    for (uint32_t i = 0; i < valueCount && !r->failed; i++) {
        uint64_t keyIndex = readVarInt(r);
        if (!readerHas(r, 1) || keyIndex >= keyCount) {
            r->failed = YES;
            break;
        }
        uint8_t type = r->bytes[r->offset++];
        id value = nil;
        switch (type) {
        case NSNibArchiveValueInt8:
        case NSNibArchiveValueInt16:
        case NSNibArchiveValueInt32:
        case NSNibArchiveValueInt64:
            value = [NSNumber numberWithLongLong: readSignedLittle(r, (size_t) 1 << type)];
            break;
        case NSNibArchiveValueTrue:
            value = [NSNumber numberWithBool: YES];
            break;
        case NSNibArchiveValueFalse:
            value = [NSNumber numberWithBool: NO];
            break;
        case NSNibArchiveValueFloat: {
            uint32_t bits = (uint32_t) readSignedLittle(r, 4);
            float f;
            memcpy(&f, &bits, 4);
            value = [NSNumber numberWithFloat: f];
            break;
        }
        case NSNibArchiveValueDouble: {
            uint64_t bits = (uint64_t) readSignedLittle(r, 8);
            double d;
            memcpy(&d, &bits, 8);
            value = [NSNumber numberWithDouble: d];
            break;
        }
        case NSNibArchiveValueData: {
            size_t length = (size_t) readVarInt(r);
            if (readerHas(r, length)) {
                value = [NSData dataWithBytes: r->bytes + r->offset length: length];
                r->offset += length;
            }
            break;
        }
        case NSNibArchiveValueNil:
            value = [NSNull null];
            break;
        case NSNibArchiveValueObject: {
            uint32_t index = (uint32_t) readSignedLittle(r, 4);
            if (index >= objectCount)
                r->failed = YES;
            value = [NSValue valueWithRange: NSMakeRange(index, 0)];
            break;
        }
        default:
            r->failed = YES;
            break;
        }
        if (value == nil)
            r->failed = YES;
        if (r->failed)
            break;
        [valueKeys addObject: [keys objectAtIndex: (NSUInteger) keyIndex]];
        [values addObject: value];
    }

    // Objetos: (clase, primer valor, cantidad).
    uint32_t *objectClass = calloc(objectCount ? objectCount : 1, sizeof(uint32_t));
    uint64_t *objectFirst = calloc(objectCount ? objectCount : 1, sizeof(uint64_t));
    uint64_t *objectValueCount = calloc(objectCount ? objectCount : 1, sizeof(uint64_t));
    r->offset = objectOffset;
    for (uint32_t i = 0; i < objectCount && !r->failed; i++) {
        objectClass[i] = (uint32_t) readVarInt(r);
        objectFirst[i] = readVarInt(r);
        objectValueCount[i] = readVarInt(r);
        if (objectClass[i] >= classCount || objectFirst[i] > [values count] ||
            objectValueCount[i] > [values count] - objectFirst[i])
            r->failed = YES;
    }

    NSData *result = nil;
    if (!r->failed) {
        // $objects: «$null», los objetos (corridos un lugar) y al final una
        // entrada {$classname} por clase.
        NSMutableArray *objects = [NSMutableArray arrayWithCapacity: objectCount + classCount + 1];
        [objects addObject: @"$null"];

        // Convierte un valor leído al de un keyed archive.
        id (^plistValue)(id) = ^id(id value) {
            if (value == [NSNull null])
                return makeUID(0);
            if ([value isKindOfClass: [NSValue class]] && ![value isKindOfClass: [NSNumber class]])
                return makeUID((uint32_t) [value rangeValue].location + 1);
            return value;
        };

        uint32_t root = 0;
        for (uint32_t i = 0; i < objectCount; i++) {
            NSString *className = [classes objectAtIndex: objectClass[i]];
            NSRange range = NSMakeRange((NSUInteger) objectFirst[i], (NSUInteger) objectValueCount[i]);
            NSArray *ownKeys = [valueKeys subarrayWithRange: range];
            NSArray *ownValues = [values subarrayWithRange: range];

            if ([className isEqualToString: @"NSIBObjectData"] && root == 0)
                root = i + 1;

            // Las cadenas van sueltas: NSKeyedArchiver las guarda así.
            if (isStringClass(className)) {
                NSUInteger at = [ownKeys indexOfObject: @"NS.bytes"];
                if (at == NSNotFound)
                    at = [ownKeys indexOfObject: @"NS.string"];
                id raw = at != NSNotFound ? [ownValues objectAtIndex: at] : nil;
                NSString *string = @"";
                if ([raw isKindOfClass: [NSData class]])
                    string = [[[NSString alloc] initWithData: raw encoding: NSUTF8StringEncoding] autorelease];
                else if ([raw isKindOfClass: [NSString class]])
                    string = raw;
                [objects addObject: string != nil ? string : @""];
                continue;
            }

            NSMutableDictionary *object = [NSMutableDictionary dictionary];
            [object setObject: makeUID(objectCount + 1 + objectClass[i]) forKey: @"$class"];

            NSMutableArray *items = [NSMutableArray array];
            for (NSUInteger j = 0; j < [ownKeys count]; j++) {
                NSString *key = [ownKeys objectAtIndex: j];
                id value = plistValue([ownValues objectAtIndex: j]);
                if ([key isEqualToString: NSNibArchiveEmptyKey])
                    [items addObject: value];
                else if ([object objectForKey: key] == nil)
                    [object setObject: value forKey: key];
            }

            if ([className hasSuffix: @"Dictionary"]) {
                NSMutableArray *dictKeys = [NSMutableArray array];
                NSMutableArray *dictObjects = [NSMutableArray array];
                for (NSUInteger j = 0; j + 1 < [items count]; j += 2) {
                    [dictKeys addObject: [items objectAtIndex: j]];
                    [dictObjects addObject: [items objectAtIndex: j + 1]];
                }
                [object setObject: dictKeys forKey: @"NS.keys"];
                [object setObject: dictObjects forKey: @"NS.objects"];
            } else if ([items count] > 0 || [className hasSuffix: @"Array"] || [className hasSuffix: @"Set"]) {
                [object setObject: items forKey: @"NS.objects"];
            }
            [objects addObject: object];
        }

        for (NSString *className in classes)
            [objects addObject: [NSDictionary dictionaryWithObjectsAndKeys:
                    className, @"$classname",
                    [NSArray arrayWithObjects: className, @"NSObject", nil], @"$classes",
                    nil]];

        NSDictionary *top = [NSDictionary dictionaryWithObject: makeUID(root != 0 ? root : 1)
                                                        forKey: @"IB.objectdata"];
        NSDictionary *plist = [NSDictionary dictionaryWithObjectsAndKeys:
                @"NSKeyedArchiver", @"$archiver",
                [NSNumber numberWithInt: 100000], @"$version",
                objects, @"$objects",
                top, @"$top",
                nil];

        result = [NSPropertyListSerialization dataWithPropertyList: plist
                                                            format: NSPropertyListBinaryFormat_v1_0
                                                           options: 0
                                                             error: NULL];

        // Para comparar con nib.py: DARLING_NIB_DUMP=/ruta guarda el plist.
        const char *dump = getenv("DARLING_NIB_DUMP");
        if (dump != NULL && result != nil)
            [result writeToFile: [NSString stringWithUTF8String: dump] atomically: NO];
    }

    free(objectClass);
    free(objectFirst);
    free(objectValueCount);
    return result;
}
