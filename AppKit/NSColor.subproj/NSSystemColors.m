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

// Fork: colores del sistema medidos en macOS 12.7.6 (Monterey) por Mint-Macos
// (darling-pruebas/apariencia-monterey-20261027/colores.json, MedirApariencia:
// performAsCurrentDrawingAppearance, sRGB, acento por omisión) en las cuatro
// apariencias: Aqua, DarkAqua, VibrantLight y VibrantDark. Generado desde ese
// JSON. Antes vivían en X11Display; son de AppKit, no del backend, y así sirven
// con cualquiera. NSColor_catalog los consulta antes que al backend.

#import "NSSystemColors.h"
#import <AppKit/NSAppearance.h>

typedef struct {
    NSString *name;
    CGFloat rgba[NSSystemColorAppearanceCount][4];
} NSMeasuredColor;

static const NSMeasuredColor measuredColors[] = {
    { @"alternatingContentBackgroundColor",
      { { 0.957f, 0.961f, 0.961f, 1 }, { 1, 1, 1, 0.047f }, { 0.957f, 0.961f, 0.961f, 1 }, { 0.071f, 0.071f, 0.071f, 1 } } },
    { @"controlAccentColor",
      { { 0, 0.478f, 1, 1 }, { 0, 0.478f, 1, 1 }, { 0, 0.439f, 0.961f, 1 }, { 0, 0.478f, 1, 1 } } },
    { @"controlBackgroundColor",
      { { 1, 1, 1, 1 }, { 0.118f, 0.118f, 0.118f, 1 }, { 1, 1, 1, 1 }, { 0.118f, 0.118f, 0.118f, 1 } } },
    { @"controlColor",
      { { 1, 1, 1, 1 }, { 1, 1, 1, 0.247f }, { 1, 1, 1, 1 }, { 0.235f, 0.235f, 0.235f, 1 } } },
    { @"controlTextColor",
      { { 0, 0, 0, 0.847f }, { 1, 1, 1, 0.847f }, { 0.298f, 0.298f, 0.298f, 1 }, { 0.898f, 0.898f, 0.898f, 1 } } },
    { @"disabledControlTextColor",
      { { 0, 0, 0, 0.247f }, { 1, 1, 1, 0.247f }, { 0.776f, 0.776f, 0.776f, 1 }, { 0.255f, 0.255f, 0.255f, 1 } } },
    { @"findHighlightColor",
      { { 1, 1, 0, 1 }, { 1, 1, 0, 1 }, { 1, 1, 0, 1 }, { 1, 1, 0, 1 } } },
    { @"gridColor",
      { { 0.902f, 0.902f, 0.902f, 1 }, { 0.102f, 0.102f, 0.102f, 1 }, { 0.902f, 0.902f, 0.902f, 1 }, { 0.137f, 0.137f, 0.137f, 1 } } },
    { @"headerTextColor",
      { { 0, 0, 0, 0.847f }, { 1, 1, 1, 1 }, { 0, 0, 0, 0.847f }, { 1, 1, 1, 1 } } },
    { @"keyboardFocusIndicatorColor",
      { { 0, 0.404f, 0.957f, 0.498f }, { 0.102f, 0.663f, 1, 0.498f }, { 0, 0.196f, 0.847f, 0.498f }, { 0.102f, 0.663f, 1, 0.498f } } },
    { @"labelColor",
      { { 0, 0, 0, 0.847f }, { 1, 1, 1, 0.847f }, { 0, 0, 0, 0.698f }, { 1, 1, 1, 0.898f } } },
    { @"linkColor",
      { { 0, 0.408f, 0.855f, 1 }, { 0.255f, 0.612f, 1, 1 }, { 0, 0.369f, 0.816f, 1 }, { 0.255f, 0.612f, 1, 1 } } },
    { @"placeholderTextColor",
      { { 0, 0, 0, 0.247f }, { 1, 1, 1, 0.247f }, { 0.776f, 0.776f, 0.776f, 1 }, { 0.255f, 0.255f, 0.255f, 1 } } },
    { @"quaternaryLabelColor",
      { { 0, 0, 0, 0.098f }, { 1, 1, 1, 0.098f }, { 0.902f, 0.902f, 0.902f, 1 }, { 0.137f, 0.137f, 0.137f, 1 } } },
    { @"secondaryLabelColor",
      { { 0, 0, 0, 0.498f }, { 1, 1, 1, 0.549f }, { 0.502f, 0.502f, 0.502f, 1 }, { 0.486f, 0.486f, 0.486f, 1 } } },
    { @"selectedContentBackgroundColor",
      { { 0, 0.388f, 0.882f, 1 }, { 0, 0.345f, 0.816f, 1 }, { 0, 0.353f, 0.843f, 1 }, { 0, 0.345f, 0.816f, 1 } } },
    { @"selectedControlTextColor",
      { { 0, 0, 0, 0.847f }, { 1, 1, 1, 0.847f }, { 0.298f, 0.298f, 0.298f, 1 }, { 0.898f, 0.898f, 0.898f, 1 } } },
    { @"selectedMenuItemTextColor",
      { { 1, 1, 1, 1 }, { 1, 1, 1, 1 }, { 1, 1, 1, 1 }, { 1, 1, 1, 1 } } },
    { @"selectedTextBackgroundColor",
      { { 0.702f, 0.843f, 1, 1 }, { 0.247f, 0.388f, 0.545f, 1 }, { 0.749f, 0.859f, 0.988f, 1 }, { 0.247f, 0.388f, 0.545f, 1 } } },
    { @"separatorColor",
      { { 0, 0, 0, 0.098f }, { 1, 1, 1, 0.098f }, { 0.902f, 0.902f, 0.902f, 1 }, { 0.137f, 0.137f, 0.137f, 1 } } },
    { @"shadowColor",
      { { 0, 0, 0, 1 }, { 0, 0, 0, 1 }, { 0, 0, 0, 1 }, { 0, 0, 0, 1 } } },
    { @"systemBlueColor",
      { { 0, 0.478f, 1, 1 }, { 0.039f, 0.518f, 1, 1 }, { 0, 0.439f, 0.961f, 1 }, { 0.078f, 0.557f, 1, 1 } } },
    { @"systemBrownColor",
      { { 0.635f, 0.518f, 0.369f, 1 }, { 0.675f, 0.557f, 0.408f, 1 }, { 0.596f, 0.478f, 0.329f, 1 }, { 0.714f, 0.596f, 0.447f, 1 } } },
    { @"systemCyanColor",
      { { 0.333f, 0.745f, 0.941f, 1 }, { 0.353f, 0.784f, 0.961f, 1 }, { 0.255f, 0.686f, 0.863f, 1 }, { 0.353f, 0.804f, 0.98f, 1 } } },
    { @"systemGrayColor",
      { { 0.557f, 0.557f, 0.576f, 1 }, { 0.596f, 0.596f, 0.616f, 1 }, { 0.518f, 0.518f, 0.537f, 1 }, { 0.635f, 0.635f, 0.655f, 1 } } },
    { @"systemGreenColor",
      { { 0.157f, 0.804f, 0.255f, 1 }, { 0.196f, 0.843f, 0.294f, 1 }, { 0.118f, 0.765f, 0.216f, 1 }, { 0.235f, 1, 0.333f, 1 } } },
    { @"systemIndigoColor",
      { { 0.345f, 0.337f, 0.839f, 1 }, { 0.369f, 0.361f, 0.902f, 1 }, { 0.329f, 0.322f, 0.8f, 1 }, { 0.388f, 0.38f, 0.949f, 1 } } },
    { @"systemMintColor",
      { { 0, 0.78f, 0.745f, 1 }, { 0.388f, 0.902f, 0.886f, 1 }, { 0, 0.741f, 0.706f, 1 }, { 0.424f, 0.878f, 0.859f, 1 } } },
    { @"systemOrangeColor",
      { { 1, 0.584f, 0, 1 }, { 1, 0.624f, 0.039f, 1 }, { 0.961f, 0.545f, 0, 1 }, { 1, 0.663f, 0.078f, 1 } } },
    { @"systemPinkColor",
      { { 1, 0.176f, 0.333f, 1 }, { 1, 0.216f, 0.373f, 1 }, { 0.961f, 0.137f, 0.294f, 1 }, { 1, 0.255f, 0.412f, 1 } } },
    { @"systemPurpleColor",
      { { 0.686f, 0.322f, 0.871f, 1 }, { 0.749f, 0.353f, 0.949f, 1 }, { 0.624f, 0.294f, 0.788f, 1 }, { 0.8f, 0.396f, 1, 1 } } },
    { @"systemRedColor",
      { { 1, 0.231f, 0.188f, 1 }, { 1, 0.271f, 0.227f, 1 }, { 0.961f, 0.192f, 0.149f, 1 }, { 1, 0.31f, 0.267f, 1 } } },
    { @"systemTealColor",
      { { 0.349f, 0.678f, 0.769f, 1 }, { 0.416f, 0.769f, 0.863f, 1 }, { 0.18f, 0.655f, 0.741f, 1 }, { 0.267f, 0.831f, 0.929f, 1 } } },
    { @"systemYellowColor",
      { { 1, 0.8f, 0, 1 }, { 1, 0.839f, 0.039f, 1 }, { 0.961f, 0.761f, 0, 1 }, { 1, 0.878f, 0.078f, 1 } } },
    { @"tertiaryLabelColor",
      { { 0, 0, 0, 0.259f }, { 1, 1, 1, 0.247f }, { 0.749f, 0.749f, 0.749f, 1 }, { 0.255f, 0.255f, 0.255f, 1 } } },
    { @"textBackgroundColor",
      { { 1, 1, 1, 1 }, { 0.118f, 0.118f, 0.118f, 1 }, { 1, 1, 1, 1 }, { 0.118f, 0.118f, 0.118f, 1 } } },
    { @"textColor",
      { { 0, 0, 0, 1 }, { 1, 1, 1, 1 }, { 0, 0, 0, 1 }, { 1, 1, 1, 1 } } },
    { @"underPageBackgroundColor",
      { { 0.588f, 0.588f, 0.588f, 0.898f }, { 0.157f, 0.157f, 0.157f, 1 }, { 0.588f, 0.588f, 0.588f, 0.898f }, { 0.157f, 0.157f, 0.157f, 1 } } },
    { @"unemphasizedSelectedContentBackgroundColor",
      { { 0.863f, 0.863f, 0.863f, 1 }, { 0.275f, 0.275f, 0.275f, 1 }, { 0.863f, 0.863f, 0.863f, 1 }, { 0.275f, 0.275f, 0.275f, 1 } } },
    { @"unemphasizedSelectedTextColor",
      { { 0, 0, 0, 1 }, { 1, 1, 1, 1 }, { 0, 0, 0, 1 }, { 1, 1, 1, 1 } } },
    { @"windowBackgroundColor",
      { { 0.925f, 0.925f, 0.925f, 1 }, { 0.196f, 0.196f, 0.196f, 1 }, { 0.925f, 0.925f, 0.925f, 1 }, { 0.129f, 0.129f, 0.129f, 1 } } },
    { @"windowFrameTextColor",
      { { 0, 0, 0, 0.847f }, { 1, 1, 1, 0.847f }, { 0.298f, 0.298f, 0.298f, 1 }, { 0.898f, 0.898f, 0.898f, 1 } } },
};

NSColor *NSSystemColorWithName(NSString *name, NSSystemColorAppearance appearance) {
    size_t count = sizeof(measuredColors) / sizeof(measuredColors[0]);
    for (size_t i = 0; i < count; i++) {
        if ([measuredColors[i].name isEqualToString: name]) {
            const CGFloat *c = measuredColors[i].rgba[appearance];
            return [NSColor colorWithSRGBRed: c[0] green: c[1] blue: c[2] alpha: c[3]];
        }
    }
    return nil;
}

NSSystemColorAppearance NSSystemColorCurrentAppearance(void) {
    NSArray *names = @[ NSAppearanceNameAqua, NSAppearanceNameDarkAqua, NSAppearanceNameVibrantLight,
                        NSAppearanceNameVibrantDark ];
    NSAppearanceName match =
            [[NSAppearance currentAppearance] bestMatchFromAppearancesWithNames: names];
    NSUInteger i = match ? [names indexOfObject: match] : NSNotFound;
    return i == NSNotFound ? NSSystemColorAppearanceAqua : (NSSystemColorAppearance) i;
}
