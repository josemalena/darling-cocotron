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

#import <Foundation/NSData.h>

// Fork: los nib que compila ibtool desde Xcode 10 (y los de las apps de
// Monterey en adelante) vienen en formato «NIBArchive», no como el plist de
// NSKeyedArchiver que Cocotron sabe leer.

// Si los datos empiezan con la firma «NIBArchive».
BOOL NSNibArchiveIsArchive(NSData *data);

// Convierte un NIBArchive en un plist binario con la forma de un
// NSKeyedArchiver ($objects, $top con IB.objectdata), para dárselo a
// NSKeyedUnarchiver. Devuelve nil si el archivo no se puede leer.
NSData *NSNibArchiveCreateKeyedArchiveData(NSData *data);
