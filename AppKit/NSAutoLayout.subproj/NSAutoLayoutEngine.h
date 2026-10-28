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

// Fork: el motor de Auto Layout de una ventana. Arma el sistema entero con
// LayoutSolver cada vez que algo cambió, y pone los frames.

#import <Foundation/Foundation.h>

@class NSView, NSWindow;

// Algo cambió en el layout de la ventana (una restricción, el tamaño…).
void NSAutoLayoutSetNeedsLayout(NSWindow *window);

// Resuelve y aplica, si hace falta, sobre la vista raíz de la ventana.
void NSAutoLayoutLayoutIfNeeded(NSWindow *window, NSView *root);
