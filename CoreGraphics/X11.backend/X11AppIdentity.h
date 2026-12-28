/*
 This file is part of Darling.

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

/* Fork: cómo reconoce el escritorio a la app dueña de una ventana.
 *
 * - WM_CLASS: res_name es el ejecutable y res_class «darling-» más el bundle
 *   id, en minúsculas. Con la clase igual al ejecutable, el Dock confundía
 *   Calculator con una app de Linux del mismo nombre; así cada app tiene la
 *   suya, y keyd las cubre a todas con una sola sección [darling-*].
 * - _DARLING_APP_NAME (UTF8_STRING): el nombre de la app, no el título de la
 *   ventana, para el Dock, ⌘Tab y Force Quit cuando no hay un .desktop. */
#ifndef X11_APP_IDENTITY_H
#define X11_APP_IDENTITY_H

#import <Foundation/Foundation.h>
#include <X11/Xlib.h>
#include <X11/Xatom.h>
#include <X11/Xutil.h>
#include <string.h>

#define X11_APP_NAME_PROPERTY "_DARLING_APP_NAME"

static inline void X11AppIdentityPublish(Display *display, Window window) {
    NSBundle *bundle = [NSBundle mainBundle];
    NSString *processName = [[NSProcessInfo processInfo] processName];
    NSString *bundleID = [bundle bundleIdentifier];
    NSString *windowClass = [[@"darling-" stringByAppendingString:
            [bundleID length] ? bundleID : processName] lowercaseString];
    XClassHint classHint = {.res_name = (char *) [processName UTF8String],
                            .res_class = (char *) [windowClass UTF8String]};
    XSetClassHint(display, window, &classHint);

    NSString *appName = [bundle objectForInfoDictionaryKey: @"CFBundleDisplayName"];
    if (![appName isKindOfClass: [NSString class]] || [appName length] == 0)
        appName = [bundle objectForInfoDictionaryKey: @"CFBundleName"];
    if (![appName isKindOfClass: [NSString class]] || [appName length] == 0)
        appName = processName;
    const char *utf8 = [appName UTF8String];
    XChangeProperty(display, window, XInternAtom(display, X11_APP_NAME_PROPERTY, False),
                    XInternAtom(display, "UTF8_STRING", False), 8, PropModeReplace,
                    (const unsigned char *) utf8, (int) strlen(utf8));
}

/* El nombre que publicó X11AppIdentityPublish, o nil si la ventana no lo trae. */
static inline NSString *X11AppIdentityName(Display *display, Window window) {
    Atom property = XInternAtom(display, X11_APP_NAME_PROPERTY, True);
    if (property == None)
        return nil;

    Atom type;
    int format;
    unsigned long count, remaining;
    unsigned char *data = NULL;
    NSString *name = nil;
    if (XGetWindowProperty(display, window, property, 0, 256, False,
                           XInternAtom(display, "UTF8_STRING", False), &type, &format,
                           &count, &remaining, &data) == Success &&
        data != NULL && format == 8 && count > 0)
        name = [NSString stringWithUTF8String: (const char *) data];
    if (data != NULL)
        XFree(data);
    return name;
}

#endif
