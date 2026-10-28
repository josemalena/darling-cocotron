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

// Fork: Open y Save por el portal de escritorio
// (org.freedesktop.portal.FileChooser). En mint-macos lo atiende Fynder, así
// que NSOpenPanel y NSSavePanel muestran su selector y no el de Cocotron.

#import <Foundation/Foundation.h>
#import <X11/Xlib.h>

@interface X11FileChooser : NSObject {
    // Un pedido en curso (beginOpen…/beginSave…): la conexión de libdbus,
    // la ruta del Request, el bloque y el temporizador que espera la Response.
    void *_connection;
    NSString *_handle;
    id _completion;
    NSTimer *_timer;
}

// Si hay quien atienda el portal en el bus de la sesión.
+ (BOOL) isAvailable;

// Las rutas elegidas, como las ve Darling (/Users/…, /Volumes/…), o nil si se
// canceló o no se pudo preguntar.
// prompt va como el texto del botón (accept_label) y types (extensiones) como
// el filtro del selector.
+ (NSArray *) openWithTitle: (NSString *) title
                     prompt: (NSString *) prompt
                      types: (NSArray *) types
                  directory: (NSString *) directory
                   multiple: (BOOL) multiple
                directories: (BOOL) directories
                     parent: (Window) parent;

+ (NSString *) saveWithTitle: (NSString *) title
                      prompt: (NSString *) prompt
                       types: (NSArray *) types
                   directory: (NSString *) directory
                        name: (NSString *) name
                      parent: (Window) parent;

// Fork: sin esperar, como NSSavePanel begin… en macOS. Vuelven enseguida
// con el pedido (nil si no se pudo pedir) y el bloque llega después, en el
// hilo principal, con las rutas o nil si se canceló.
+ (X11FileChooser *) beginOpenWithTitle: (NSString *) title
                                 prompt: (NSString *) prompt
                                  types: (NSArray *) types
                              directory: (NSString *) directory
                               multiple: (BOOL) multiple
                            directories: (BOOL) directories
                                 parent: (Window) parent
                             completion: (void (^)(NSArray *paths)) completion;

+ (X11FileChooser *) beginSaveWithTitle: (NSString *) title
                                 prompt: (NSString *) prompt
                                  types: (NSArray *) types
                              directory: (NSString *) directory
                                   name: (NSString *) name
                                 parent: (Window) parent
                             completion: (void (^)(NSString *path)) completion;

// Cierra el selector (Request.Close) y llama al bloque con nil.
- (void) close;

@end
