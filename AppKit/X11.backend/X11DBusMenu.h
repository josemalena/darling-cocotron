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

#import <Foundation/NSObject.h>
#import <X11/Xlib.h>

// Fork: el menú principal de la app sale por DBusMenu (com.canonical.dbusmenu)
// hacia la barra de menú global del escritorio, en vez de pintarse dentro de
// cada ventana. Cada ventana se registra en com.canonical.AppMenu.Registrar.
//
// Solo se activa si al arrancar hay bus de sesión y alguien es dueño del
// Registrar; si no, todo sigue como antes (el menú dentro de la ventana).
// DARLING_MENU_GLOBAL=0 lo apaga y =1 lo fuerza aunque no haya Registrar.
@interface X11DBusMenu : NSObject

// nil si no hay barra global a la que exportar.
+ (X11DBusMenu *) sharedMenu;

- (void) registerWindow: (Window) window;
- (void) unregisterWindow: (Window) window;

// Hay que volver a mandar el árbol (por ejemplo, cambió el menú principal).
- (void) mainMenuDidChange;

@end
