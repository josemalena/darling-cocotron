/*
 This file is part of Darling.

 Copyright (C) 2019 Lubos Dolezel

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

#import <AppKit/NSAppearance.h>
#import <Foundation/Foundation.h>

NSString *const NSAppearanceNameAqua = @"NSAppearanceNameAqua";
NSString *const NSAppearanceNameDarkAqua = @"NSAppearanceNameDarkAqua";
NSString *const NSAppearanceNameSystem = @"NSAppearanceNameSystem";
NSString *const NSAppearanceNameTouchBar = @"NSAppearanceNameTouchBar";
NSString *const NSAppearanceNameLightContent = @"NSAppearanceNameLightContent";
NSString *const NSAppearanceNameVibrantDark = @"NSAppearanceNameVibrantDark";
NSString *const NSAppearanceNameVibrantLight = @"NSAppearanceNameVibrantLight";
NSString *const NSAppearanceNameAccessibilityHighContrastAqua =
        @"NSAppearanceNameAccessibilityAqua";
NSString *const NSAppearanceNameAccessibilityHighContrastDarkAqua =
        @"NSAppearanceNameAccessibilityDarkAqua";
NSString *const NSAppearanceNameAccessibilityHighContrastSystem =
        @"NSAppearanceNameAccessibilityHighContrastSystem";
NSString *const NSAppearanceNameAccessibilityHighContrastVibrantLight =
        @"NSAppearanceNameAccessibilityVibrantLight";
NSString *const NSAppearanceNameAccessibilityHighContrastVibrantDark =
        @"NSAppearanceNameAccessibilityVibrantDark";

NSString *const NSAppearanceNameControlStrip =
        @"NSAppearanceNameControlStrip"; // Undocumented

// Fork: antes appearanceNamed: devolvía [NSAppearance alloc], un objeto sin
// inicializar. Ahora hay una instancia por nombre y se sabe si es oscura.

static NSMutableDictionary *namedAppearances;
static NSAppearance *currentAppearance;

static BOOL isDarkName(NSAppearanceName name) {
    return [name isEqualToString: NSAppearanceNameDarkAqua] ||
           [name isEqualToString: NSAppearanceNameVibrantDark] ||
           [name isEqualToString: NSAppearanceNameAccessibilityHighContrastDarkAqua] ||
           [name isEqualToString: NSAppearanceNameAccessibilityHighContrastVibrantDark];
}

NSAppearance *NSAppearanceForSystem(void) {
    // Pendiente: leer claro u oscuro del tema de Cinnamon.
    return [NSAppearance appearanceNamed: NSAppearanceNameAqua];
}

@implementation NSAppearance

@synthesize name = _name;

- (instancetype) _initWithName: (NSAppearanceName) name {
    self = [super init];
    if (self != nil)
        _name = [name copy];
    return self;
}

+ (NSAppearance *) appearanceNamed: (NSAppearanceName) name {
    if (name == nil)
        return nil;
    @synchronized(self) {
        if (namedAppearances == nil)
            namedAppearances = [NSMutableDictionary new];
        NSAppearance *appearance = [namedAppearances objectForKey: name];
        if (appearance == nil) {
            appearance = [[[NSAppearance alloc] _initWithName: name] autorelease];
            [namedAppearances setObject: appearance forKey: name];
        }
        return appearance;
    }
}

+ (NSAppearance *) currentAppearance {
    return currentAppearance != nil ? currentAppearance : NSAppearanceForSystem();
}

+ (void) setCurrentAppearance: (NSAppearance *) appearance {
    [appearance retain];
    [currentAppearance release];
    currentAppearance = appearance;
}

- (BOOL) allowsVibrancy {
    return NO;
}

// Fork: método privado que usan las apps de Apple para teñir controles; sin
// tinte, la misma apariencia.
- (NSAppearance *) appearanceByApplyingTintColor: (id) tintColor {
    return self;
}

// Devuelve el primer nombre de la lista que sea del mismo tono (claro u
// oscuro) que esta apariencia; si ninguno lo es, el primero.
- (NSAppearanceName) bestMatchFromAppearancesWithNames: (NSArray<NSAppearanceName> *) appearances {
    BOOL dark = isDarkName(_name);
    for (NSAppearanceName candidate in appearances) {
        if ([candidate isEqualToString: _name])
            return candidate;
    }
    for (NSAppearanceName candidate in appearances) {
        if (isDarkName(candidate) == dark)
            return candidate;
    }
    return [appearances count] > 0 ? [appearances objectAtIndex: 0] : nil;
}

- (void) dealloc {
    [_name release];
    [super dealloc];
}

- (void) encodeWithCoder: (NSCoder *) aCoder {
}

// Las que trae un nib se toman como la del sistema: todavía no se sabe en qué
// clave guarda el nombre.
- (id) initWithCoder: (NSCoder *) aDecoder {
    NSAppearance *system = [NSAppearanceForSystem() retain];
    [self release];
    return system;
}

+ (BOOL) supportsSecureCoding
{
    return YES;
}

@end
