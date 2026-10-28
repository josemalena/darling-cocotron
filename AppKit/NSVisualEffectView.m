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

#import <AppKit/NSVisualEffectView.h>
#import <AppKit/NSAppearance.h>
#import <AppKit/NSColor.h>
#import <AppKit/NSGraphics.h>
#import <AppKit/NSImage.h>
#import <AppKit/NSCell.h>
#import <Foundation/NSKeyedArchiver.h>

// Antes era un stub que se tragaba todo mensaje con la firma «v@:» (los
// setters con argumento llegaban mal y los getters devolvían basura).

@implementation NSVisualEffectView

@synthesize material = _material;
@synthesize blendingMode = _blendingMode;
@synthesize state = _state;
@synthesize emphasized = _emphasized;
@synthesize maskImage = _maskImage;

- (instancetype) initWithFrame: (NSRect) frame {
    if ((self = [super initWithFrame: frame])) {
        _material = NSVisualEffectMaterialAppearanceBased;
        _blendingMode = NSVisualEffectBlendingModeBehindWindow;
        _state = NSVisualEffectStateFollowsWindowActiveState;
    }
    return self;
}

// Las claves del nib (las mismas que los nombres de las propiedades en IB).
- (instancetype) initWithCoder: (NSCoder *) coder {
    if ((self = [super initWithCoder: coder])) {
        if ([coder allowsKeyedCoding]) {
            _material = [coder decodeIntegerForKey: @"NSMaterial"];
            _blendingMode = [coder containsValueForKey: @"NSBlendingMode"]
                    ? [coder decodeIntegerForKey: @"NSBlendingMode"]
                    : NSVisualEffectBlendingModeBehindWindow;
            _state = [coder decodeIntegerForKey: @"NSState"];
            _emphasized = [coder decodeBoolForKey: @"NSEmphasized"];
        }
    }
    return self;
}

- (void) dealloc {
    [_maskImage release];
    [super dealloc];
}

- (void) setMaterial: (NSVisualEffectMaterial) material {
    _material = material;
    [self setNeedsDisplay: YES];
}

- (void) setBlendingMode: (NSVisualEffectBlendingMode) blendingMode {
    _blendingMode = blendingMode;
    [self setNeedsDisplay: YES];
}

- (void) setState: (NSVisualEffectState) state {
    _state = state;
    [self setNeedsDisplay: YES];
}

- (BOOL) isOpaque {
    return NO;
}

- (BOOL) allowsVibrancy {
    return YES;
}

- (NSBackgroundStyle) interiorBackgroundStyle {
    return [self _isDark] ? NSBackgroundStyleDark : NSBackgroundStyleLight;
}

- (BOOL) _isDark {
    NSAppearanceName match = [[self effectiveAppearance]
            bestMatchFromAppearancesWithNames: @[ NSAppearanceNameAqua, NSAppearanceNameDarkAqua ]];
    return [match isEqualToString: NSAppearanceNameDarkAqua] ||
           _material == NSVisualEffectMaterialDark ||
           _material == NSVisualEffectMaterialUltraDark ||
           _material == NSVisualEffectMaterialHUDWindow;
}

// H: el promedio del material sin desenfoque, mientras llega la medición de
// Mint-Macos (materiales × blending sobre fondo conocido, en Monterey). El
// oscuro sale de la captura de Calculator en Monterey: su fondo es
// (72, 67, 76) sobre un escritorio violeta; aquí, gris neutro.
- (NSColor *) _fillColor {
    if ([self _isDark]) {
        switch (_material) {
        case NSVisualEffectMaterialHUDWindow:
        case NSVisualEffectMaterialUltraDark:
            return [NSColor colorWithSRGBRed: 0.12 green: 0.12 blue: 0.12 alpha: 0.95];
        case NSVisualEffectMaterialContentBackground:
        case NSVisualEffectMaterialUnderPageBackground:
            return [NSColor colorWithSRGBRed: 0.118 green: 0.118 blue: 0.118 alpha: 1];
        default:
            return [NSColor colorWithSRGBRed: 0.27 green: 0.27 blue: 0.28 alpha: 1];
        }
    }
    switch (_material) {
    case NSVisualEffectMaterialSelection:
        return [NSColor selectedContentBackgroundColor];
    case NSVisualEffectMaterialContentBackground:
        return [NSColor colorWithSRGBRed: 1 green: 1 blue: 1 alpha: 1];
    default:
        return [NSColor colorWithSRGBRed: 0.925 green: 0.925 blue: 0.925 alpha: 1];
    }
}

- (void) drawRect: (NSRect) rect {
    [[self _fillColor] setFill];
    NSRectFillUsingOperation(rect, NSCompositeSourceOver);
}

@end
