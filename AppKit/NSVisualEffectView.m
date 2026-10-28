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

// El gris de cada material, medido en macOS 12.7.6 por Mint-Macos
// (darling-pruebas/apariencia-monterey-20261027/vev.json): el píxel de un
// NSVisualEffectView activo sobre un fondo #808080, en VibrantDark (tono
// oscuro) y VibrantLight (claro), detrás de la ventana (behindWindow) y
// dentro (withinWindow). Sin desenfoque en X11, se pinta ese gris sólido. Se
// promedian los tres canales: en esa Mac salía con el tinte violeta de su
// fondo de pantalla. Por número de material (0–21, el 21 es el de
// Calculator). -1: transparente (depende de lo que haya detrás).
// H: withinWindow dio el mismo color sobre los dos fondos; puede ser el
// relleno de respaldo de una app que no está activa.
static const short materialGrays[22][4] = {
    // oscuro behind, oscuro within, claro behind, claro within
    { 60, 42, 221, 226 }, // 00-appearanceBased
    { 166, 240, 166, 240 }, // 01-light
    { 83, 41, 83, 41 }, // 02-dark
    { 75, 51, 221, 197 }, // 03-titlebar
    { 85, 67, 197, 201 }, // 04-selection
    { 69, 41, 208, 230 }, // 05-menu
    { 78, 38, 196, 234 }, // 06-popover
    { 60, 42, 221, 226 }, // 07-sidebar
    { 179, 215, 179, 215 }, // 08-mediumLight
    { 50, 29, 50, 29 }, // 09-ultraDark
    { 54, 30, 230, 204 }, // 10-headerView
    { 37, 37, 255, 255 }, // 11-sheet
    { 38, 38, 238, 238 }, // 12-windowBackground
    { 95, 32, 182, 238 }, // 13-hudWindow
    { 10, -1, 10, -1 }, // 14-fullScreenUI
    { 87, 35, 182, 238 }, // 15-sin-nombre-15
    { 78, 38, 196, 234 }, // 16-sin-nombre-16
    { 60, 42, 221, 226 }, // 17-toolTip
    { 38, 38, 255, 255 }, // 18-contentBackground
    { 60, 42, 196, 234 }, // 19-underWindowBackground
    { 95, 32, 174, 240 }, // 20-underPageBackground
    { 60, 42, 221, 226 }, // 21-sin-nombre-21
};

- (NSColor *) _fillColor {
    NSInteger material = (_material >= 0 && _material < 22) ? _material : 0;
    NSAppearanceName match = [[self effectiveAppearance]
            bestMatchFromAppearancesWithNames: @[ NSAppearanceNameAqua, NSAppearanceNameDarkAqua ]];
    BOOL dark = [match isEqualToString: NSAppearanceNameDarkAqua];
    BOOL within = _blendingMode == NSVisualEffectBlendingModeWithinWindow;
    short gray = materialGrays[material][(dark ? 0 : 2) + (within ? 1 : 0)];
    if (gray < 0)
        return nil;
    return [NSColor colorWithSRGBRed: gray / 255.0 green: gray / 255.0 blue: gray / 255.0 alpha: 1];
}

- (void) drawRect: (NSRect) rect {
    NSColor *fill = [self _fillColor];
    if (fill == nil)
        return;
    [fill setFill];
    NSRectFillUsingOperation(rect, NSCompositeSourceOver);
}

@end
