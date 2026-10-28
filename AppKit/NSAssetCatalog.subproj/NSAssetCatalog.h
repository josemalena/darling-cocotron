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

// Fork: el Assets.car de un bundle, para +[NSImage imageNamed:]. En macOS
// esto lo hace CoreUI (privado); aquí se lee con CarReader.

#import <Foundation/Foundation.h>

@class NSImage;

@interface NSAssetCatalog : NSObject

// El catálogo del bundle (Resources/Assets.car), abierto una sola vez; nil si
// el bundle no tiene o no se puede abrir.
+ (NSAssetCatalog *) catalogForBundle: (NSBundle *) bundle;

// Una imagen nueva con una representación por cada escala que haya (1x y
// 2x), o nil si el catálogo no la tiene en mapa de bits.
- (NSImage *) imageNamed: (NSString *) name;

@end
