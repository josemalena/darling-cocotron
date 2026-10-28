/* Copyright (c) 2006-2007 Christopher J. W. Lloyd

Permission is hereby granted, free of charge, to any person obtaining a copy of
this software and associated documentation files (the "Software"), to deal in
the Software without restriction, including without limitation the rights to
use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of
the Software, and to permit persons to whom the Software is furnished to do so,
subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS
FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR
COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER
IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN
CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */

#import <AppKit/NSColor_CGColor.h>
#import <AppKit/NSColor_catalog.h>
#import <AppKit/NSDisplay.h>
#import <AppKit/NSGraphics.h>
#import <AppKit/NSAppearance.h>
#import "NSSystemColors.h"

@interface NSColor (NSAppKitPrivate)
- (CGColorRef) CGColorRef;
@end

void NSColorSetCatalogColor(NSColorListName catalogName, NSColorName colorName,
                            NSColor *color);
NSColor *NSColorGetCatalogColor(NSColorListName catalogName,
                                NSColorName colorName);

@implementation NSColor_catalog

// Fork: un color del catálogo «System» (labelColor, controlBackgroundColor…)
// no es fijo: se resuelve con la apariencia actual cada vez que se usa, como
// en AppKit (NSView la pone mientras dibuja). Se guarda uno por tono.
static BOOL currentAppearanceIsDark(void) {
    NSAppearanceName match = [[NSAppearance currentAppearance]
            bestMatchFromAppearancesWithNames: @[ NSAppearanceNameAqua, NSAppearanceNameDarkAqua ]];
    return [match isEqualToString: NSAppearanceNameDarkAqua];
}

- (NSColor *) _resolvedColor {
    if (![_catalogName isEqualToString: @"System"])
        return _color;
    BOOL dark = currentAppearanceIsDark();
    NSColor **slot = dark ? &_darkColor : &_color;
    if (*slot == nil) {
        // Primero lo medido en Monterey; lo demás, del backend.
        NSColor *color = NSSystemColorWithName(_colorName, dark);
        if (color == nil)
            color = [[NSDisplay currentDisplay] colorWithName: _colorName];
        *slot = [color copy];
    }
    return *slot;
}

- initWithCatalogName: (NSColorListName) catalogName
            colorName: (NSColorName) colorName
                color: (NSColor *) color
{
    _catalogName = [catalogName copy];
    _colorName = [colorName copy];
    _color = [color copy];
    return self;
}

- (void) dealloc {
    [_colorName release];
    [_catalogName release];
    [_color release];
    [_darkColor release];
    NSDeallocateObject(self);
    return;
    [super dealloc];
}

- (BOOL) isEqual: otherObject {
    if (self == otherObject)
        return YES;

    if ([otherObject isKindOfClass: [self class]]) {
        NSColor_catalog *other = otherObject;

        return ([_catalogName isEqualToString: other->_catalogName] &&
                [_colorName isEqualToString: other->_colorName]);
    }

    return NO;
}

- (NSString *) description {
    return [NSString stringWithFormat: @"<%@ catalogName: %@ colorName: %@>",
                                       [[self class] description], _catalogName,
                                       _colorName];
}

+ (NSColor *) colorWithCatalogName: (NSColorListName) catalogName
                         colorName: (NSColorName) colorName
{
    return [[[self alloc]
            initWithCatalogName: catalogName
                      colorName: colorName
                          // Los del sistema se resuelven al usarlos.
                          color: [catalogName isEqualToString: @"System"]
                                         ? nil
                                         : [[NSDisplay currentDisplay]
                                                   colorWithName: colorName]]
            autorelease];
}

+ (NSColor *) colorWithCatalogName: (NSColorListName) catalogName
                         colorName: (NSColorName) colorName
                             color: (NSColor *) color
{
    if (NSColorGetCatalogColor(catalogName, colorName) == nil)
        NSColorSetCatalogColor(catalogName, colorName, color);

    return [[[self alloc] initWithCatalogName: catalogName
                                    colorName: colorName
                                        color: color] autorelease];
}

- (NSColorSpaceName) colorSpaceName {
    return NSNamedColorSpace;
}

- (NSColorListName) catalogNameComponent {
    return _catalogName;
}

- (NSColorName) colorNameComponent {
    return _colorName;
}

- (NSImage *) patternImage {
    return [[self _resolvedColor] patternImage];
}

- (CGColorRef) CGColor {
    NSColor *color = [self _resolvedColor];
    if (color != nil)
        return [color CGColor];

    return nil;
}

- (NSColor *) colorUsingColorSpaceName: (NSColorSpaceName) colorSpace {
    return [self colorUsingColorSpaceName: colorSpace device: nil];
}

- (NSColor *) colorUsingColorSpaceName: (NSColorSpaceName) colorSpace
                                device: (NSDictionary *) device
{
    if ([colorSpace isEqualToString: [self colorSpaceName]])
        return self;

    // Fork: antes reemplazaba _color por la conversión y perdía el original.
    return [[self _resolvedColor] colorUsingColorSpaceName: colorSpace device: device];
}

- (CGColorRef) CGColorRef {
    return [self CGColor];
}

- (void) setFill {
    [[self _resolvedColor] setFill];
}

- (void) setStroke {
    [[self _resolvedColor] setStroke];
}

- (NSColor *) highlightWithLevel: (CGFloat) level {
    printf("STUB %s\n", __PRETTY_FUNCTION__);

    level = MIN(1.0, MAX(0.0, level));

    // TODO: verify if it is a use of blendedColorWithFraction:ofColor:
    // that use highlightColor
    // NSLog(@"Level %f", level);

    return self;
}

@end
