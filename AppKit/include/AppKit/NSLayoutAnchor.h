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

// Fork: los anchors (también los de eje X e Y) se definen en Foundation, como
// en macOS 12, donde vienen de CoreAutoLayout reexportados por Foundation.
// AppKit no define ninguno; si los definiera, el runtime avisaría «implemented
// in both».
#import <Foundation/NSLayoutAnchor.h>
