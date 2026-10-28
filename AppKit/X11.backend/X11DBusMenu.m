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

// El menú principal por DBusMenu, para la barra global de mint-macos (ver
// X11DBusMenu.h). La barra lee:
//   - el registro: com.canonical.AppMenu.Registrar.RegisterWindow(u xid, o ruta),
//     una vez por ventana, con el xid de la ventana cliente;
//   - el menú: la interfaz com.canonical.dbusmenu en esa ruta (GetLayout,
//     GetGroupProperties, GetProperty, Event, EventGroup, AboutToShow,
//     AboutToShowGroup; señales LayoutUpdated e ItemsPropertiesUpdated).
// El id 0 es la raíz; sus hijos son los menús de arriba. El primero (el de
// la app) va marcado con x-constanza-app-menu, como acordado con Dev-Dock.
//
// libdbus es la nativa del host, envuelta por Darling (usr/lib/native/
// libdbus.dylib). Sus funciones y estructuras se declaran aquí a mano, con la
// misma forma que en libdbus 1.14, para no meter headers del host en el SDK.

#import "X11DBusMenu.h"
#import <AppKit/NSApplication.h>
#import <AppKit/NSEvent.h>
#import <AppKit/NSMenu.h>
#import <AppKit/NSMenuItem.h>
#import <CoreFoundation/CoreFoundation.h>
#import <Foundation/Foundation.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>

// --- libdbus (declaraciones propias) ------------------------------------------

typedef struct DBusConnection DBusConnection;
typedef struct DBusMessage DBusMessage;
typedef uint32_t dbus_bool_t;

typedef struct {
    const char *name;
    const char *message;
    unsigned int dummy1 : 1, dummy2 : 1, dummy3 : 1, dummy4 : 1, dummy5 : 1;
    void *padding1;
} DBusError;

typedef struct {
    void *dummy1;
    void *dummy2;
    uint32_t dummy3;
    int dummy4, dummy5, dummy6, dummy7, dummy8, dummy9, dummy10, dummy11;
    int pad1;
    void *pad2;
    void *pad3;
} DBusMessageIter;

typedef enum {
    DBUS_HANDLER_RESULT_HANDLED,
    DBUS_HANDLER_RESULT_NOT_YET_HANDLED,
    DBUS_HANDLER_RESULT_NEED_MEMORY
} DBusHandlerResult;

typedef struct {
    void (*unregister_function)(DBusConnection *, void *);
    DBusHandlerResult (*message_function)(DBusConnection *, DBusMessage *, void *);
    void (*pad1)(void *);
    void (*pad2)(void *);
    void (*pad3)(void *);
    void (*pad4)(void *);
} DBusObjectPathVTable;

enum { DBUS_BUS_SESSION = 0 };
enum { DBUS_DISPATCH_DATA_REMAINS = 0 };

#define DBUS_TYPE_INVALID ((int) '\0')
#define DBUS_TYPE_BOOLEAN ((int) 'b')
#define DBUS_TYPE_INT32 ((int) 'i')
#define DBUS_TYPE_UINT32 ((int) 'u')
#define DBUS_TYPE_STRING ((int) 's')
#define DBUS_TYPE_OBJECT_PATH ((int) 'o')
#define DBUS_TYPE_ARRAY ((int) 'a')
#define DBUS_TYPE_VARIANT ((int) 'v')
#define DBUS_TYPE_STRUCT ((int) 'r')
#define DBUS_TYPE_DICT_ENTRY ((int) 'e')

extern void dbus_error_init(DBusError *error);
extern void dbus_error_free(DBusError *error);
extern dbus_bool_t dbus_error_is_set(const DBusError *error);
extern DBusConnection *dbus_bus_get(int type, DBusError *error);
extern dbus_bool_t dbus_bus_name_has_owner(DBusConnection *connection, const char *name, DBusError *error);
extern void dbus_connection_set_exit_on_disconnect(DBusConnection *connection, dbus_bool_t exit_on_disconnect);
extern dbus_bool_t dbus_connection_register_object_path(DBusConnection *connection, const char *path,
                                                        const DBusObjectPathVTable *vtable, void *user_data);
extern dbus_bool_t dbus_connection_get_unix_fd(DBusConnection *connection, int *fd);
extern dbus_bool_t dbus_connection_read_write(DBusConnection *connection, int timeout_milliseconds);
extern int dbus_connection_dispatch(DBusConnection *connection);
extern dbus_bool_t dbus_connection_send(DBusConnection *connection, DBusMessage *message, uint32_t *serial);
extern void dbus_connection_flush(DBusConnection *connection);
extern DBusMessage *dbus_message_new_method_call(const char *destination, const char *path,
                                                 const char *iface, const char *method);
extern DBusMessage *dbus_message_new_method_return(DBusMessage *method_call);
extern DBusMessage *dbus_message_new_signal(const char *path, const char *iface, const char *name);
extern DBusMessage *dbus_message_new_error(DBusMessage *reply_to, const char *error_name, const char *error_message);
extern void dbus_message_unref(DBusMessage *message);
extern dbus_bool_t dbus_message_is_method_call(DBusMessage *message, const char *iface, const char *method);
extern dbus_bool_t dbus_message_iter_init(DBusMessage *message, DBusMessageIter *iter);
extern void dbus_message_iter_init_append(DBusMessage *message, DBusMessageIter *iter);
extern int dbus_message_iter_get_arg_type(DBusMessageIter *iter);
extern void dbus_message_iter_get_basic(DBusMessageIter *iter, void *value);
extern dbus_bool_t dbus_message_iter_next(DBusMessageIter *iter);
extern void dbus_message_iter_recurse(DBusMessageIter *iter, DBusMessageIter *sub);
extern dbus_bool_t dbus_message_iter_append_basic(DBusMessageIter *iter, int type, const void *value);
extern dbus_bool_t dbus_message_iter_open_container(DBusMessageIter *iter, int type,
                                                    const char *contained_signature, DBusMessageIter *sub);
extern dbus_bool_t dbus_message_iter_close_container(DBusMessageIter *iter, DBusMessageIter *sub);

// --- Constantes --------------------------------------------------------------

static const char *const MenuPath = "/MenuBar";
static const char *const MenuInterface = "com.canonical.dbusmenu";
static const char *const RegistrarName = "com.canonical.AppMenu.Registrar";
static const char *const RegistrarPath = "/com/canonical/AppMenu/Registrar";
static const char *const PropertiesInterface = "org.freedesktop.DBus.Properties";

// --- Armar mensajes ----------------------------------------------------------

static void appendString(DBusMessageIter *iter, NSString *string) {
    const char *utf8 = [string UTF8String];
    if (utf8 == NULL)
        utf8 = "";
    dbus_message_iter_append_basic(iter, DBUS_TYPE_STRING, &utf8);
}

static void appendVariantString(DBusMessageIter *iter, NSString *string) {
    DBusMessageIter variant;
    dbus_message_iter_open_container(iter, DBUS_TYPE_VARIANT, "s", &variant);
    appendString(&variant, string);
    dbus_message_iter_close_container(iter, &variant);
}

static void appendVariantBool(DBusMessageIter *iter, BOOL value) {
    DBusMessageIter variant;
    dbus_bool_t b = value ? 1 : 0;
    dbus_message_iter_open_container(iter, DBUS_TYPE_VARIANT, "b", &variant);
    dbus_message_iter_append_basic(&variant, DBUS_TYPE_BOOLEAN, &b);
    dbus_message_iter_close_container(iter, &variant);
}

static void appendVariantInt(DBusMessageIter *iter, int32_t value) {
    DBusMessageIter variant;
    dbus_message_iter_open_container(iter, DBUS_TYPE_VARIANT, "i", &variant);
    dbus_message_iter_append_basic(&variant, DBUS_TYPE_INT32, &value);
    dbus_message_iter_close_container(iter, &variant);
}

// Atajo en el formato de dbusmenu: aas, una lista de combinaciones, cada una
// con los modificadores y la tecla. La barra de mint-macos lee la primera.
static void appendVariantShortcut(DBusMessageIter *iter, NSArray *keys) {
    DBusMessageIter variant, outer, inner;
    dbus_message_iter_open_container(iter, DBUS_TYPE_VARIANT, "aas", &variant);
    dbus_message_iter_open_container(&variant, DBUS_TYPE_ARRAY, "as", &outer);
    dbus_message_iter_open_container(&outer, DBUS_TYPE_ARRAY, "s", &inner);
    for (NSString *key in keys)
        appendString(&inner, key);
    dbus_message_iter_close_container(&outer, &inner);
    dbus_message_iter_close_container(&variant, &outer);
    dbus_message_iter_close_container(iter, &variant);
}

static void openProperty(DBusMessageIter *dict, DBusMessageIter *entry, const char *name) {
    dbus_message_iter_open_container(dict, DBUS_TYPE_DICT_ENTRY, NULL, entry);
    dbus_message_iter_append_basic(entry, DBUS_TYPE_STRING, &name);
}

static void sendAndRelease(DBusConnection *connection, DBusMessage *message) {
    if (message == NULL)
        return;
    dbus_connection_send(connection, message, NULL);
    dbus_connection_flush(connection);
    dbus_message_unref(message);
}

// --- La clase ----------------------------------------------------------------

@interface X11DBusMenu () {
    DBusConnection *_connection;
    CFSocketRef _socket;
    CFRunLoopSourceRef _source;
    NSMutableArray *_items; // id - 1 → NSMenuItem (el id 0 es la raíz)
    NSMutableDictionary *_childrenOfMenu; // NSValue(NSMenu*) → NSArray de ids
    NSString *_fingerprint;
    uint32_t _revision;
    NSTimer *_watchTimer;
}
- (DBusHandlerResult) handleMessage: (DBusMessage *) message;
- (void) readAndDispatch;
@end

static DBusHandlerResult menuMessageFunction(DBusConnection *connection, DBusMessage *message, void *data) {
    return [(X11DBusMenu *) data handleMessage: message];
}

// La CoreFoundation de Darling no trae CFFileDescriptor; como X11Display con
// el socket de X, se usa un CFSocket sobre el fd de la conexión.
static void socketCallBack(CFSocketRef socket, CFSocketCallBackType type, CFDataRef address,
                           const void *data, void *info) {
    [(X11DBusMenu *) info readAndDispatch];
}

@implementation X11DBusMenu

+ (X11DBusMenu *) sharedMenu {
    static X11DBusMenu *shared;
    static BOOL tried;
    if (!tried) {
        tried = YES;
        const char *setting = getenv("DARLING_MENU_GLOBAL");
        if (setting == NULL || strcmp(setting, "0") != 0)
            shared = [[X11DBusMenu alloc] _initForcing: setting != NULL && strcmp(setting, "1") == 0];
    }
    return shared;
}

- (instancetype) _initForcing: (BOOL) force {
    self = [super init];
    if (self == nil)
        return nil;

    DBusError error;
    dbus_error_init(&error);
    _connection = dbus_bus_get(DBUS_BUS_SESSION, &error);
    if (_connection == NULL) {
        dbus_error_free(&error);
        [self release];
        return nil;
    }
    // Que perder el bus no tumbe la app.
    dbus_connection_set_exit_on_disconnect(_connection, 0);

    BOOL hasRegistrar = dbus_bus_name_has_owner(_connection, RegistrarName, &error);
    dbus_error_free(&error);
    if (!hasRegistrar && !force) {
        [self release];
        return nil;
    }

    static const DBusObjectPathVTable vtable = {NULL, menuMessageFunction, NULL, NULL, NULL, NULL};
    if (!dbus_connection_register_object_path(_connection, MenuPath, &vtable, self)) {
        [self release];
        return nil;
    }

    int fd = -1;
    if (dbus_connection_get_unix_fd(_connection, &fd) && fd >= 0) {
        CFSocketContext context = {0, self, NULL, NULL, NULL};
        _socket = CFSocketCreateWithNative(kCFAllocatorDefault, fd, kCFSocketReadCallBack,
                                           socketCallBack, &context);
        if (_socket != NULL) {
            // El fd es de libdbus: CFSocket no lo cierra.
            CFSocketSetSocketFlags(_socket, CFSocketGetSocketFlags(_socket) & ~kCFSocketCloseOnInvalidate);
            _source = CFSocketCreateRunLoopSource(kCFAllocatorDefault, _socket, 0);
            CFRunLoopAddSource(CFRunLoopGetMain(), _source, kCFRunLoopCommonModes);
        }
    }

    _items = [NSMutableArray new];
    _childrenOfMenu = [NSMutableDictionary new];
    _revision = 1;

    // Cocotron no avisa cuando cambia un menú: se compara una huella.
    _watchTimer = [[NSTimer scheduledTimerWithTimeInterval: 1.0
                                                    target: self
                                                  selector: @selector(_checkForChanges:)
                                                  userInfo: nil
                                                   repeats: YES] retain];
    [[NSRunLoop mainRunLoop] addTimer: _watchTimer forMode: NSRunLoopCommonModes];
    return self;
}

- (void) readAndDispatch {
    dbus_connection_read_write(_connection, 0);
    while (dbus_connection_dispatch(_connection) == DBUS_DISPATCH_DATA_REMAINS)
        ;
}

// --- Registro de ventanas ----------------------------------------------------

- (void) _callRegistrar: (const char *) method window: (Window) window {
    DBusMessage *message = dbus_message_new_method_call(RegistrarName, RegistrarPath, RegistrarName, method);
    if (message == NULL)
        return;
    DBusMessageIter iter;
    dbus_message_iter_init_append(message, &iter);
    uint32_t xid = (uint32_t) window;
    dbus_message_iter_append_basic(&iter, DBUS_TYPE_UINT32, &xid);
    if (strcmp(method, "RegisterWindow") == 0)
        dbus_message_iter_append_basic(&iter, DBUS_TYPE_OBJECT_PATH, &MenuPath);
    sendAndRelease(_connection, message);
}

- (void) registerWindow: (Window) window {
    [self _callRegistrar: "RegisterWindow" window: window];
}

- (void) unregisterWindow: (Window) window {
    [self _callRegistrar: "UnregisterWindow" window: window];
}

// --- El árbol ----------------------------------------------------------------

static NSValue *keyForMenu(NSMenu *menu) {
    return [NSValue valueWithPointer: menu];
}

// Numera los ítems visibles recorriendo el menú principal en orden. Mientras
// la estructura no cambie, los ids se repiten entre una vuelta y otra.
- (void) _numberMenu: (NSMenu *) menu {
    if (menu == nil)
        return;
    [menu update];
    NSMutableArray *children = [NSMutableArray array];
    for (NSMenuItem *item in [menu itemArray]) {
        if ([item isHidden])
            continue;
        [_items addObject: item];
        [children addObject: [NSNumber numberWithUnsignedInteger: [_items count]]];
        if ([item hasSubmenu])
            [self _numberMenu: [item submenu]];
    }
    [_childrenOfMenu setObject: children forKey: keyForMenu(menu)];
}

- (void) _rebuild {
    [_items removeAllObjects];
    [_childrenOfMenu removeAllObjects];
    [self _numberMenu: [NSApp mainMenu]];
}

- (NSMenuItem *) _itemWithId: (int32_t) identifier {
    if (identifier <= 0 || (NSUInteger) identifier > [_items count])
        return nil;
    return [_items objectAtIndex: identifier - 1];
}

- (NSArray *) _childrenOfId: (int32_t) identifier {
    NSMenu *menu = identifier == 0 ? [NSApp mainMenu] : [[self _itemWithId: identifier] submenu];
    NSArray *children = menu != nil ? [_childrenOfMenu objectForKey: keyForMenu(menu)] : nil;
    return children != nil ? children : [NSArray array];
}

static NSString *labelFor(NSMenuItem *item) {
    // En dbusmenu «_» marca la tecla de acceso; un guion bajo literal va doble.
    return [[item title] stringByReplacingOccurrencesOfString: @"_" withString: @"__"];
}

// El nombre GTK/X de una tecla especial de AppKit, o nil si es un carácter.
static NSString *specialKeyName(unichar c) {
    switch (c) {
    case '\r': case 0x03: return @"Return";
    case '\t': return @"Tab";
    case 0x1b: return @"Escape";
    case ' ': return @"space";
    case 0x7f: case 0x08: return @"BackSpace";
    case NSDeleteFunctionKey: return @"Delete";
    case NSUpArrowFunctionKey: return @"Up";
    case NSDownArrowFunctionKey: return @"Down";
    case NSLeftArrowFunctionKey: return @"Left";
    case NSRightArrowFunctionKey: return @"Right";
    case NSHomeFunctionKey: return @"Home";
    case NSEndFunctionKey: return @"End";
    case NSPageUpFunctionKey: return @"Page_Up";
    case NSPageDownFunctionKey: return @"Page_Down";
    }
    if (c >= NSF1FunctionKey && c <= NSF35FunctionKey)
        return [NSString stringWithFormat: @"F%d", (int) (c - NSF1FunctionKey + 1)];
    return nil;
}

// Convenio de la barra de mint-macos (Dev-Dock, 27-10-2026): keyd entrega el
// ⌘ físico como Control, así que ⌘ va como «Control» y la barra pinta ⌘
// («Super» saldría como ◆). ⌥ va como «Alt» y ⇧ siempre explícito: una
// mayúscula sola no pinta ⇧. El ⌃ de la Mac no tiene equivalente en la barra.
static NSArray *shortcutFor(NSMenuItem *item) {
    NSString *key = [item keyEquivalent];
    if ([key length] == 0)
        return nil;
    NSUInteger mask = [item keyEquivalentModifierMask];
    NSMutableArray *keys = [NSMutableArray array];
    if (mask & NSCommandKeyMask)
        [keys addObject: @"Control"];
    if ((mask & NSShiftKeyMask) || ![key isEqualToString: [key lowercaseString]])
        [keys addObject: @"Shift"];
    if (mask & NSAlternateKeyMask)
        [keys addObject: @"Alt"];
    NSString *special = specialKeyName([key characterAtIndex: 0]);
    [keys addObject: special != nil ? special : [key lowercaseString]];
    return keys;
}

- (void) _appendPropertiesOfId: (int32_t) identifier to: (DBusMessageIter *) iter {
    DBusMessageIter dict, entry;
    dbus_message_iter_open_container(iter, DBUS_TYPE_ARRAY, "{sv}", &dict);

    if (identifier == 0) {
        openProperty(&dict, &entry, "children-display");
        appendVariantString(&entry, @"submenu");
        dbus_message_iter_close_container(&dict, &entry);
        dbus_message_iter_close_container(iter, &dict);
        return;
    }

    NSMenuItem *item = [self _itemWithId: identifier];
    // En un NIBArchive el separador llega con título vacío y sin la clave
    // NSIsSeparator, así que Cocotron no lo marca: se reconoce aquí.
    BOOL separator = [item isSeparatorItem] ||
                     ([[item title] length] == 0 && ![item hasSubmenu] && [item action] == NULL);
    if (separator) {
        openProperty(&dict, &entry, "type");
        appendVariantString(&entry, @"separator");
        dbus_message_iter_close_container(&dict, &entry);
    } else if (item != nil) {
        openProperty(&dict, &entry, "label");
        appendVariantString(&entry, labelFor(item));
        dbus_message_iter_close_container(&dict, &entry);

        // Un menú de arriba no tiene acción y Cocotron lo da por deshabilitado;
        // lo que abre un submenú siempre se puede abrir.
        if (![item isEnabled] && ![item hasSubmenu]) {
            openProperty(&dict, &entry, "enabled");
            appendVariantBool(&entry, NO);
            dbus_message_iter_close_container(&dict, &entry);
        }
        if ([item hasSubmenu]) {
            openProperty(&dict, &entry, "children-display");
            appendVariantString(&entry, @"submenu");
            dbus_message_iter_close_container(&dict, &entry);
        }
        if ([item state] != NSOffState) {
            openProperty(&dict, &entry, "toggle-type");
            appendVariantString(&entry, @"checkmark");
            dbus_message_iter_close_container(&dict, &entry);
            openProperty(&dict, &entry, "toggle-state");
            appendVariantInt(&entry, [item state] == NSOnState ? 1 : -1);
            dbus_message_iter_close_container(&dict, &entry);
        }
        NSArray *shortcut = shortcutFor(item);
        if (shortcut != nil) {
            openProperty(&dict, &entry, "shortcut");
            appendVariantShortcut(&entry, shortcut);
            dbus_message_iter_close_container(&dict, &entry);
        }
        // El primer menú de arriba es el de la app (convención con Dev-Dock).
        NSArray *top = [self _childrenOfId: 0];
        if ([top count] > 0 && [[top objectAtIndex: 0] intValue] == identifier) {
            openProperty(&dict, &entry, "x-constanza-app-menu");
            appendVariantBool(&entry, YES);
            dbus_message_iter_close_container(&dict, &entry);
        }
    }
    dbus_message_iter_close_container(iter, &dict);
}

// (ia{sv}av): id, propiedades e hijos como variantes del mismo tipo.
- (void) _appendLayoutOfId: (int32_t) identifier depth: (int32_t) depth to: (DBusMessageIter *) iter {
    DBusMessageIter structure, children;
    dbus_message_iter_open_container(iter, DBUS_TYPE_STRUCT, NULL, &structure);
    dbus_message_iter_append_basic(&structure, DBUS_TYPE_INT32, &identifier);
    [self _appendPropertiesOfId: identifier to: &structure];
    dbus_message_iter_open_container(&structure, DBUS_TYPE_ARRAY, "v", &children);
    if (depth != 0) {
        for (NSNumber *child in [self _childrenOfId: identifier]) {
            DBusMessageIter variant;
            dbus_message_iter_open_container(&children, DBUS_TYPE_VARIANT, "(ia{sv}av)", &variant);
            [self _appendLayoutOfId: [child intValue] depth: depth > 0 ? depth - 1 : -1 to: &variant];
            dbus_message_iter_close_container(&children, &variant);
        }
    }
    dbus_message_iter_close_container(&structure, &children);
    dbus_message_iter_close_container(iter, &structure);
}

// --- Cambios -----------------------------------------------------------------

- (NSString *) _computeFingerprint {
    NSMutableString *print = [NSMutableString string];
    for (NSMenuItem *item in _items)
        [print appendFormat: @"%@|%d|%ld|%d|%@;", [item title], [item isEnabled], (long) [item state],
                             [item hasSubmenu], [item keyEquivalent]];
    return print;
}

- (void) _emitLayoutUpdated {
    _revision++;
    DBusMessage *signal = dbus_message_new_signal(MenuPath, MenuInterface, "LayoutUpdated");
    if (signal == NULL)
        return;
    DBusMessageIter iter;
    int32_t parent = 0;
    dbus_message_iter_init_append(signal, &iter);
    dbus_message_iter_append_basic(&iter, DBUS_TYPE_UINT32, &_revision);
    dbus_message_iter_append_basic(&iter, DBUS_TYPE_INT32, &parent);
    sendAndRelease(_connection, signal);
}

- (void) _checkForChanges: (NSTimer *) timer {
    [self _rebuild];
    NSString *print = [self _computeFingerprint];
    if (_fingerprint != nil && ![print isEqualToString: _fingerprint])
        [self _emitLayoutUpdated];
    [_fingerprint release];
    _fingerprint = [print copy];
}

- (void) mainMenuDidChange {
    [self _rebuild];
    [_fingerprint release];
    _fingerprint = [[self _computeFingerprint] copy];
    [self _emitLayoutUpdated];
}

// --- Métodos de com.canonical.dbusmenu ----------------------------------------

- (DBusMessage *) _replyGetLayout: (DBusMessage *) message {
    DBusMessageIter args;
    int32_t parent = 0, depth = -1;
    if (dbus_message_iter_init(message, &args)) {
        if (dbus_message_iter_get_arg_type(&args) == DBUS_TYPE_INT32)
            dbus_message_iter_get_basic(&args, &parent);
        if (dbus_message_iter_next(&args) && dbus_message_iter_get_arg_type(&args) == DBUS_TYPE_INT32)
            dbus_message_iter_get_basic(&args, &depth);
    }
    [self _rebuild];
    DBusMessage *reply = dbus_message_new_method_return(message);
    DBusMessageIter iter;
    dbus_message_iter_init_append(reply, &iter);
    dbus_message_iter_append_basic(&iter, DBUS_TYPE_UINT32, &_revision);
    [self _appendLayoutOfId: parent depth: depth to: &iter];
    return reply;
}

// Lee un «ai» del mensaje.
static NSArray *readIdArray(DBusMessageIter *args) {
    NSMutableArray *ids = [NSMutableArray array];
    if (dbus_message_iter_get_arg_type(args) != DBUS_TYPE_ARRAY)
        return ids;
    DBusMessageIter sub;
    dbus_message_iter_recurse(args, &sub);
    while (dbus_message_iter_get_arg_type(&sub) == DBUS_TYPE_INT32) {
        int32_t value;
        dbus_message_iter_get_basic(&sub, &value);
        [ids addObject: [NSNumber numberWithInt: value]];
        if (!dbus_message_iter_next(&sub))
            break;
    }
    return ids;
}

- (DBusMessage *) _replyGetGroupProperties: (DBusMessage *) message {
    DBusMessageIter args;
    NSArray *ids = dbus_message_iter_init(message, &args) ? readIdArray(&args) : [NSArray array];
    [self _rebuild];
    DBusMessage *reply = dbus_message_new_method_return(message);
    DBusMessageIter iter, array;
    dbus_message_iter_init_append(reply, &iter);
    dbus_message_iter_open_container(&iter, DBUS_TYPE_ARRAY, "(ia{sv})", &array);
    for (NSNumber *number in ids) {
        DBusMessageIter structure;
        int32_t identifier = [number intValue];
        dbus_message_iter_open_container(&array, DBUS_TYPE_STRUCT, NULL, &structure);
        dbus_message_iter_append_basic(&structure, DBUS_TYPE_INT32, &identifier);
        [self _appendPropertiesOfId: identifier to: &structure];
        dbus_message_iter_close_container(&array, &structure);
    }
    dbus_message_iter_close_container(&iter, &array);
    return reply;
}

// Un clic en la barra: la acción del ítem, como si se eligiera en el menú. Se
// hace después de contestar, fuera del despacho de D-Bus.
- (void) _performItem: (NSMenuItem *) item {
    if ([item isEnabled] && ![item hasSubmenu] && [item action] != NULL)
        [NSApp sendAction: [item action] to: [item target] from: item];
}

- (void) _handleEventForId: (int32_t) identifier name: (const char *) name {
    if (name == NULL || strcmp(name, "clicked") != 0)
        return;
    NSMenuItem *item = [self _itemWithId: identifier];
    if (item != nil)
        [self performSelector: @selector(_performItem:) withObject: item afterDelay: 0];
}

- (DBusMessage *) _replyEvent: (DBusMessage *) message {
    DBusMessageIter args;
    int32_t identifier = 0;
    const char *name = NULL;
    if (dbus_message_iter_init(message, &args)) {
        if (dbus_message_iter_get_arg_type(&args) == DBUS_TYPE_INT32)
            dbus_message_iter_get_basic(&args, &identifier);
        if (dbus_message_iter_next(&args) && dbus_message_iter_get_arg_type(&args) == DBUS_TYPE_STRING)
            dbus_message_iter_get_basic(&args, &name);
    }
    [self _handleEventForId: identifier name: name];
    return dbus_message_new_method_return(message);
}

// EventGroup: a(isvu) → ai (los ids que no existían).
- (DBusMessage *) _replyEventGroup: (DBusMessage *) message {
    DBusMessageIter args, array;
    NSMutableArray *missing = [NSMutableArray array];
    if (dbus_message_iter_init(message, &args) && dbus_message_iter_get_arg_type(&args) == DBUS_TYPE_ARRAY) {
        dbus_message_iter_recurse(&args, &array);
        while (dbus_message_iter_get_arg_type(&array) == DBUS_TYPE_STRUCT) {
            DBusMessageIter structure;
            int32_t identifier = 0;
            const char *name = NULL;
            dbus_message_iter_recurse(&array, &structure);
            dbus_message_iter_get_basic(&structure, &identifier);
            if (dbus_message_iter_next(&structure))
                dbus_message_iter_get_basic(&structure, &name);
            if ([self _itemWithId: identifier] == nil)
                [missing addObject: [NSNumber numberWithInt: identifier]];
            else
                [self _handleEventForId: identifier name: name];
            if (!dbus_message_iter_next(&array))
                break;
        }
    }
    DBusMessage *reply = dbus_message_new_method_return(message);
    DBusMessageIter iter, ids;
    dbus_message_iter_init_append(reply, &iter);
    dbus_message_iter_open_container(&iter, DBUS_TYPE_ARRAY, "i", &ids);
    for (NSNumber *number in missing) {
        int32_t value = [number intValue];
        dbus_message_iter_append_basic(&ids, DBUS_TYPE_INT32, &value);
    }
    dbus_message_iter_close_container(&iter, &ids);
    return reply;
}

// AboutToShow: se valida el menú (enabled, estados) y si cambió se avisa.
- (DBusMessage *) _replyAboutToShow: (DBusMessage *) message group: (BOOL) group {
    [self _checkForChanges: nil];
    DBusMessage *reply = dbus_message_new_method_return(message);
    DBusMessageIter iter;
    dbus_message_iter_init_append(reply, &iter);
    if (group) {
        DBusMessageIter updates, missing;
        dbus_message_iter_open_container(&iter, DBUS_TYPE_ARRAY, "i", &updates);
        dbus_message_iter_close_container(&iter, &updates);
        dbus_message_iter_open_container(&iter, DBUS_TYPE_ARRAY, "i", &missing);
        dbus_message_iter_close_container(&iter, &missing);
    } else {
        dbus_bool_t needUpdate = 0;
        dbus_message_iter_append_basic(&iter, DBUS_TYPE_BOOLEAN, &needUpdate);
    }
    return reply;
}

// org.freedesktop.DBus.Properties del objeto: Version, TextDirection, Status.
- (void) _appendInterfaceProperty: (const char *) name to: (DBusMessageIter *) iter {
    if (strcmp(name, "Version") == 0) {
        DBusMessageIter variant;
        uint32_t version = 3;
        dbus_message_iter_open_container(iter, DBUS_TYPE_VARIANT, "u", &variant);
        dbus_message_iter_append_basic(&variant, DBUS_TYPE_UINT32, &version);
        dbus_message_iter_close_container(iter, &variant);
    } else if (strcmp(name, "TextDirection") == 0) {
        appendVariantString(iter, @"ltr");
    } else {
        appendVariantString(iter, @"normal");
    }
}

- (DBusMessage *) _replyProperties: (DBusMessage *) message all: (BOOL) all {
    DBusMessage *reply = dbus_message_new_method_return(message);
    DBusMessageIter iter;
    dbus_message_iter_init_append(reply, &iter);
    if (all) {
        static const char *const names[] = {"Version", "TextDirection", "Status"};
        DBusMessageIter dict;
        dbus_message_iter_open_container(&iter, DBUS_TYPE_ARRAY, "{sv}", &dict);
        for (size_t i = 0; i < sizeof(names) / sizeof(names[0]); i++) {
            DBusMessageIter entry;
            openProperty(&dict, &entry, names[i]);
            [self _appendInterfaceProperty: names[i] to: &entry];
            dbus_message_iter_close_container(&dict, &entry);
        }
        dbus_message_iter_close_container(&iter, &dict);
    } else {
        DBusMessageIter args;
        const char *name = "Status";
        if (dbus_message_iter_init(message, &args) && dbus_message_iter_next(&args) &&
            dbus_message_iter_get_arg_type(&args) == DBUS_TYPE_STRING)
            dbus_message_iter_get_basic(&args, &name);
        [self _appendInterfaceProperty: name to: &iter];
    }
    return reply;
}

- (DBusHandlerResult) handleMessage: (DBusMessage *) message {
    DBusMessage *reply = NULL;
    @autoreleasepool {
        if (dbus_message_is_method_call(message, MenuInterface, "GetLayout"))
            reply = [self _replyGetLayout: message];
        else if (dbus_message_is_method_call(message, MenuInterface, "GetGroupProperties"))
            reply = [self _replyGetGroupProperties: message];
        else if (dbus_message_is_method_call(message, MenuInterface, "Event"))
            reply = [self _replyEvent: message];
        else if (dbus_message_is_method_call(message, MenuInterface, "EventGroup"))
            reply = [self _replyEventGroup: message];
        else if (dbus_message_is_method_call(message, MenuInterface, "AboutToShow"))
            reply = [self _replyAboutToShow: message group: NO];
        else if (dbus_message_is_method_call(message, MenuInterface, "AboutToShowGroup"))
            reply = [self _replyAboutToShow: message group: YES];
        else if (dbus_message_is_method_call(message, PropertiesInterface, "Get"))
            reply = [self _replyProperties: message all: NO];
        else if (dbus_message_is_method_call(message, PropertiesInterface, "GetAll"))
            reply = [self _replyProperties: message all: YES];
        else if (dbus_message_is_method_call(message, MenuInterface, "GetProperty"))
            reply = dbus_message_new_error(message, "org.freedesktop.DBus.Error.NotSupported",
                                           "GetProperty no está implementado; use GetGroupProperties");
    }
    if (reply == NULL)
        return DBUS_HANDLER_RESULT_NOT_YET_HANDLED;
    sendAndRelease(_connection, reply);
    return DBUS_HANDLER_RESULT_HANDLED;
}

@end
