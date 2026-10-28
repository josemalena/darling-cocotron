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

// El portal: OpenFile/SaveFile(s parent_window, s title, a{sv} options) → o
// handle. La respuesta llega después como señal Response(u code, a{sv}
// results) de org.freedesktop.portal.Request en ese handle; results["uris"]
// es un «as» de URIs file://. Para no perder la señal, se suscribe antes de
// llamar a la ruta que el portal va a usar:
// /org/freedesktop/portal/desktop/request/<nombre único sin «:» y con «_» en
// vez de «.»>/<handle_token>.
//
// Las rutas: el portal (Fynder) habla en rutas del host y la app en rutas de
// Darling. darlingserver monta en el prefijo los /Users, /Volumes y
// /Applications del host (mint-macos: /Users → /home, /Volumes →
// /media/<usuario>); lo demás se ve por /Volumes/SystemRoot.
//
// libdbus es la nativa del host, envuelta por Darling; se declara a mano como
// en X11DBusMenu.m. Conexión privada: no se mezcla con la del menú global.

#import "X11FileChooser.h"
#import <AppKit/NSApplication.h>
#import <AppKit/NSPanel.h>
#include <stdint.h>
#include <string.h>
#include <unistd.h>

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

enum { DBUS_BUS_SESSION = 0 };

#define DBUS_TYPE_INVALID ((int) '\0')
#define DBUS_TYPE_BYTE ((int) 'y')
#define DBUS_TYPE_BOOLEAN ((int) 'b')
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
extern DBusConnection *dbus_bus_get_private(int type, DBusError *error);
extern const char *dbus_bus_get_unique_name(DBusConnection *connection);
extern dbus_bool_t dbus_bus_name_has_owner(DBusConnection *connection, const char *name, DBusError *error);
extern void dbus_bus_add_match(DBusConnection *connection, const char *rule, DBusError *error);
extern void dbus_connection_set_exit_on_disconnect(DBusConnection *connection, dbus_bool_t exit_on_disconnect);
extern void dbus_connection_close(DBusConnection *connection);
extern void dbus_connection_unref(DBusConnection *connection);
extern dbus_bool_t dbus_connection_read_write(DBusConnection *connection, int timeout_milliseconds);
extern dbus_bool_t dbus_connection_send(DBusConnection *connection, DBusMessage *message, uint32_t *serial);
extern void dbus_connection_flush(DBusConnection *connection);
extern DBusMessage *dbus_connection_pop_message(DBusConnection *connection);
extern DBusMessage *dbus_connection_send_with_reply_and_block(DBusConnection *connection, DBusMessage *message,
                                                              int timeout_milliseconds, DBusError *error);
extern DBusMessage *dbus_message_new_method_call(const char *destination, const char *path,
                                                 const char *iface, const char *method);
extern void dbus_message_unref(DBusMessage *message);
extern dbus_bool_t dbus_message_is_signal(DBusMessage *message, const char *iface, const char *signal_name);
extern const char *dbus_message_get_path(DBusMessage *message);
extern dbus_bool_t dbus_message_iter_init(DBusMessage *message, DBusMessageIter *iter);
extern void dbus_message_iter_init_append(DBusMessage *message, DBusMessageIter *iter);
extern int dbus_message_iter_get_arg_type(DBusMessageIter *iter);
extern void dbus_message_iter_get_basic(DBusMessageIter *iter, void *value);
extern dbus_bool_t dbus_message_iter_next(DBusMessageIter *iter);
extern void dbus_message_iter_recurse(DBusMessageIter *iter, DBusMessageIter *sub);
extern dbus_bool_t dbus_message_iter_append_basic(DBusMessageIter *iter, int type, const void *value);
extern dbus_bool_t dbus_message_iter_append_fixed_array(DBusMessageIter *iter, int element_type,
                                                        const void *value, int n_elements);
extern dbus_bool_t dbus_message_iter_open_container(DBusMessageIter *iter, int type,
                                                    const char *contained_signature, DBusMessageIter *sub);
extern dbus_bool_t dbus_message_iter_close_container(DBusMessageIter *iter, DBusMessageIter *sub);

static const char *const PortalName = "org.freedesktop.portal.Desktop";
static const char *const PortalPath = "/org/freedesktop/portal/desktop";
static const char *const ChooserInterface = "org.freedesktop.portal.FileChooser";
static const char *const RequestInterface = "org.freedesktop.portal.Request";
static NSString *const SystemRoot = @"/Volumes/SystemRoot";

// --- Rutas del host y de Darling -----------------------------------------------

// Las rutas de macOS del host y a qué apuntan allá (/Users → /home…).
static NSArray *hostMacDirectories(void) {
    NSMutableArray *pairs = [NSMutableArray array];
    NSFileManager *fm = [NSFileManager defaultManager];
    for (NSString *mac in @[ @"/Users", @"/Volumes", @"/Applications" ]) {
        NSString *inHost = [SystemRoot stringByAppendingString: mac];
        BOOL isDirectory = NO;
        if (![fm fileExistsAtPath: inHost isDirectory: &isDirectory] || !isDirectory)
            continue;
        NSString *target = [fm destinationOfSymbolicLinkAtPath: inHost error: NULL];
        if (target == nil)
            target = mac;
        else if (![target isAbsolutePath])
            target = [@"/" stringByAppendingString: target];
        [pairs addObject: @[ mac, [target stringByStandardizingPath] ]];
    }
    return pairs;
}

static NSString *replacePrefix(NSString *path, NSString *from, NSString *to) {
    if ([path isEqualToString: from])
        return to;
    if ([path hasPrefix: [from stringByAppendingString: @"/"]])
        return [to stringByAppendingString: [path substringFromIndex: [from length]]];
    return nil;
}

static NSString *darlingPathForHostPath(NSString *hostPath) {
    for (NSArray *pair in hostMacDirectories()) {
        NSString *path = replacePrefix(hostPath, pair[1], pair[0]);
        if (path != nil)
            return path;
    }
    return [SystemRoot stringByAppendingString: hostPath];
}

static NSString *hostPathForDarlingPath(NSString *path) {
    if (path == nil)
        return nil;
    NSString *host = replacePrefix(path, SystemRoot, @"");
    if (host != nil)
        return [host length] ? host : @"/";
    for (NSArray *pair in hostMacDirectories()) {
        host = replacePrefix(path, pair[0], pair[1]);
        if (host != nil)
            return host;
    }
    return nil; // dentro del prefijo: el host no la tiene
}

// --- Mensajes ------------------------------------------------------------------

static void appendString(DBusMessageIter *iter, NSString *string) {
    const char *utf8 = [string UTF8String] ?: "";
    dbus_message_iter_append_basic(iter, DBUS_TYPE_STRING, &utf8);
}

static void openEntry(DBusMessageIter *dict, DBusMessageIter *entry, DBusMessageIter *variant,
                      const char *key, const char *signature) {
    dbus_message_iter_open_container(dict, DBUS_TYPE_DICT_ENTRY, NULL, entry);
    dbus_message_iter_append_basic(entry, DBUS_TYPE_STRING, &key);
    dbus_message_iter_open_container(entry, DBUS_TYPE_VARIANT, signature, variant);
}

static void closeEntry(DBusMessageIter *dict, DBusMessageIter *entry, DBusMessageIter *variant) {
    dbus_message_iter_close_container(entry, variant);
    dbus_message_iter_close_container(dict, entry);
}

static void addStringOption(DBusMessageIter *dict, const char *key, NSString *value) {
    DBusMessageIter entry, variant;
    openEntry(dict, &entry, &variant, key, "s");
    appendString(&variant, value);
    closeEntry(dict, &entry, &variant);
}

static void addBoolOption(DBusMessageIter *dict, const char *key, BOOL value) {
    DBusMessageIter entry, variant;
    dbus_bool_t b = value ? 1 : 0;
    openEntry(dict, &entry, &variant, key, "b");
    dbus_message_iter_append_basic(&variant, DBUS_TYPE_BOOLEAN, &b);
    closeEntry(dict, &entry, &variant);
}

// Una ruta como «ay» terminado en cero, como la pide el portal.
static void addPathOption(DBusMessageIter *dict, const char *key, NSString *path) {
    DBusMessageIter entry, variant, bytes;
    const char *utf8 = [path fileSystemRepresentation];
    openEntry(dict, &entry, &variant, key, "ay");
    dbus_message_iter_open_container(&variant, DBUS_TYPE_ARRAY, "y", &bytes);
    dbus_message_iter_append_fixed_array(&bytes, DBUS_TYPE_BYTE, &utf8, (int) strlen(utf8) + 1);
    dbus_message_iter_close_container(&variant, &bytes);
    closeEntry(dict, &entry, &variant);
}

// filters (a(sa(us))) y current_filter ((sa(us))): un solo filtro con los
// tipos permitidos, como «*.rtf» (0 = patrón glob). Sin tipos no va nada y el
// selector muestra todo.
static void appendFilter(DBusMessageIter *iter, NSString *name, NSArray *types) {
    DBusMessageIter filter, patterns, pattern;
    dbus_message_iter_open_container(iter, DBUS_TYPE_STRUCT, NULL, &filter);
    appendString(&filter, name);
    dbus_message_iter_open_container(&filter, DBUS_TYPE_ARRAY, "(us)", &patterns);
    for (NSString *type in types) {
        uint32_t glob = 0;
        dbus_message_iter_open_container(&patterns, DBUS_TYPE_STRUCT, NULL, &pattern);
        dbus_message_iter_append_basic(&pattern, DBUS_TYPE_UINT32, &glob);
        appendString(&pattern, [type containsString: @"."] && ![type hasPrefix: @"*"] ? type
                                                                                : [@"*." stringByAppendingString: type]);
        dbus_message_iter_close_container(&patterns, &pattern);
    }
    dbus_message_iter_close_container(&filter, &patterns);
    dbus_message_iter_close_container(iter, &filter);
}

static void addFilterOptions(DBusMessageIter *dict, NSArray *types) {
    if ([types count] == 0)
        return;
    NSString *name = [types componentsJoinedByString: @", "];
    DBusMessageIter entry, variant, list;
    openEntry(dict, &entry, &variant, "filters", "a(sa(us))");
    dbus_message_iter_open_container(&variant, DBUS_TYPE_ARRAY, "(sa(us))", &list);
    appendFilter(&list, name, types);
    dbus_message_iter_close_container(&variant, &list);
    closeEntry(dict, &entry, &variant);

    openEntry(dict, &entry, &variant, "current_filter", "(sa(us))");
    appendFilter(&variant, name, types);
    closeEntry(dict, &entry, &variant);
}

// Las URIs de results["uris"], ya como rutas de Darling.
static NSArray *pathsFromResults(DBusMessageIter *results) {
    NSMutableArray *paths = [NSMutableArray array];
    DBusMessageIter dict;
    dbus_message_iter_recurse(results, &dict);
    while (dbus_message_iter_get_arg_type(&dict) == DBUS_TYPE_DICT_ENTRY) {
        DBusMessageIter entry, variant, list;
        const char *key = NULL;
        dbus_message_iter_recurse(&dict, &entry);
        dbus_message_iter_get_basic(&entry, &key);
        dbus_message_iter_next(&entry);
        if (key != NULL && strcmp(key, "uris") == 0 &&
            dbus_message_iter_get_arg_type(&entry) == DBUS_TYPE_VARIANT) {
            dbus_message_iter_recurse(&entry, &variant);
            if (dbus_message_iter_get_arg_type(&variant) == DBUS_TYPE_ARRAY) {
                dbus_message_iter_recurse(&variant, &list);
                while (dbus_message_iter_get_arg_type(&list) == DBUS_TYPE_STRING) {
                    const char *uri = NULL;
                    dbus_message_iter_get_basic(&list, &uri);
                    NSURL *url = uri ? [NSURL URLWithString: [NSString stringWithUTF8String: uri]] : nil;
                    if ([url isFileURL] && [url path] != nil)
                        [paths addObject: darlingPathForHostPath([url path])];
                    dbus_message_iter_next(&list);
                }
            }
        }
        dbus_message_iter_next(&dict);
    }
    return paths;
}

// Manda el pedido (OpenFile o SaveFile) y deja la conexión escuchando la
// Response de su Request. Devuelve la conexión, o NULL si no se pudo pedir;
// en *handle queda la ruta del Request.
static DBusConnection *sendRequest(const char *method, NSString *title, Window parent,
                                   void (^options)(DBusMessageIter *dict), NSString **handle) {
    DBusError error;
    dbus_error_init(&error);
    DBusConnection *connection = dbus_bus_get_private(DBUS_BUS_SESSION, &error);
    if (connection == NULL) {
        dbus_error_free(&error);
        return NULL;
    }
    dbus_connection_set_exit_on_disconnect(connection, 0);

    NSString *token = [NSString stringWithFormat: @"darling%d_%u", getpid(), arc4random()];
    NSString *sender = [[NSString stringWithUTF8String: dbus_bus_get_unique_name(connection)]
            substringFromIndex: 1];
    sender = [sender stringByReplacingOccurrencesOfString: @"." withString: @"_"];
    *handle = [NSString stringWithFormat: @"%s/request/%@/%@", PortalPath, sender, token];
    NSString *rule = [NSString stringWithFormat:
            @"type='signal',interface='%s',member='Response',path='%@'", RequestInterface, *handle];
    dbus_bus_add_match(connection, [rule UTF8String], &error);
    dbus_error_free(&error);

    DBusMessage *call = dbus_message_new_method_call(PortalName, PortalPath, ChooserInterface, method);
    DBusMessageIter args, dict;
    dbus_message_iter_init_append(call, &args);
    appendString(&args, parent ? [NSString stringWithFormat: @"x11:%lx", (unsigned long) parent] : @"");
    appendString(&args, title);
    dbus_message_iter_open_container(&args, DBUS_TYPE_ARRAY, "{sv}", &dict);
    addStringOption(&dict, "handle_token", token);
    addBoolOption(&dict, "modal", YES);
    options(&dict);
    dbus_message_iter_close_container(&args, &dict);

    DBusMessage *reply = dbus_connection_send_with_reply_and_block(connection, call, 10000, &error);
    dbus_message_unref(call);
    if (reply == NULL) {
        NSLog(@"X11FileChooser: %s: %s", method, error.message ? error.message : "sin respuesta");
        dbus_error_free(&error);
        dbus_connection_close(connection);
        dbus_connection_unref(connection);
        return NULL;
    }
    dbus_message_unref(reply);
    dbus_error_free(&error);
    return connection;
}

// Lee lo que haya llegado sin esperar más de `ms`. YES si llegó la Response
// del Request (en *paths, las rutas si se escogió algo).
static BOOL readResponse(DBusConnection *connection, NSString *handle, int ms, NSArray **paths) {
    BOOL done = NO;
    if (!dbus_connection_read_write(connection, ms))
        return YES; // se cayó el bus: no va a llegar
    DBusMessage *message;
    while (!done && (message = dbus_connection_pop_message(connection)) != NULL) {
        const char *path = dbus_message_get_path(message);
        if (dbus_message_is_signal(message, RequestInterface, "Response") && path != NULL &&
            strcmp(path, [handle UTF8String]) == 0) {
            DBusMessageIter iter;
            uint32_t code = 2;
            if (dbus_message_iter_init(message, &iter) &&
                dbus_message_iter_get_arg_type(&iter) == DBUS_TYPE_UINT32) {
                dbus_message_iter_get_basic(&iter, &code);
                dbus_message_iter_next(&iter);
                if (code == 0 && dbus_message_iter_get_arg_type(&iter) == DBUS_TYPE_ARRAY)
                    *paths = pathsFromResults(&iter);
            }
            done = YES;
        }
        dbus_message_unref(message);
    }
    return done;
}

static void closeConnection(DBusConnection *connection) {
    dbus_connection_close(connection);
    dbus_connection_unref(connection);
}

// Llama al método y espera su Response. nil si se canceló o falló.
static NSArray *askPortal(const char *method, NSString *title, Window parent,
                          void (^options)(DBusMessageIter *dict)) {
    NSString *handle = nil;
    DBusConnection *connection = sendRequest(method, title, parent, options, &handle);
    if (connection == NULL)
        return nil;
    NSArray *result = nil;
    // Se espera la respuesta sin límite: el usuario se toma su tiempo.
    while (!readResponse(connection, handle, 200, &result))
        ;
    closeConnection(connection);
    return [result count] ? result : nil;
}

@implementation X11FileChooser

+ (BOOL) isAvailable {
    static int available = -1;
    if (available < 0) {
        DBusError error;
        dbus_error_init(&error);
        DBusConnection *connection = dbus_bus_get_private(DBUS_BUS_SESSION, &error);
        available = connection != NULL && dbus_bus_name_has_owner(connection, PortalName, &error);
        dbus_error_free(&error);
        if (connection != NULL) {
            dbus_connection_close(connection);
            dbus_connection_unref(connection);
        }
    }
    return available;
}

+ (NSArray *) openWithTitle: (NSString *) title
                     prompt: (NSString *) prompt
                      types: (NSArray *) types
                  directory: (NSString *) directory
                   multiple: (BOOL) multiple
                directories: (BOOL) directories
                     parent: (Window) parent
{
    NSString *folder = hostPathForDarlingPath(directory);
    return askPortal("OpenFile", title, parent, ^(DBusMessageIter *dict) {
        addBoolOption(dict, "multiple", multiple);
        addBoolOption(dict, "directory", directories);
        if ([prompt length])
            addStringOption(dict, "accept_label", prompt);
        if (!directories)
            addFilterOptions(dict, types);
        if (folder != nil)
            addPathOption(dict, "current_folder", folder);
    });
}

+ (NSString *) saveWithTitle: (NSString *) title
                      prompt: (NSString *) prompt
                       types: (NSArray *) types
                   directory: (NSString *) directory
                        name: (NSString *) name
                      parent: (Window) parent
{
    NSString *folder = hostPathForDarlingPath(directory);
    NSArray *paths = askPortal("SaveFile", title, parent, ^(DBusMessageIter *dict) {
        if ([prompt length])
            addStringOption(dict, "accept_label", prompt);
        addFilterOptions(dict, types);
        if ([name length])
            addStringOption(dict, "current_name", name);
        if (folder != nil)
            addPathOption(dict, "current_folder", folder);
    });
    return [paths firstObject];
}

// --- Sin esperar --------------------------------------------------------------

// Fork: como en macOS, begin… vuelve enseguida y la respuesta llega después:
// un temporizador del run loop lee la conexión cada 50 ms (también en los
// modos modal y de seguimiento, para que no se pierda mientras otra cosa
// corre) y llama al bloque en el hilo principal.
- (instancetype) _initWithConnection: (DBusConnection *) connection
                              handle: (NSString *) handle
                          completion: (void (^)(NSArray *paths)) completion
{
    self = [super init];
    _connection = connection;
    _handle = [handle copy];
    _completion = [completion copy];
    _timer = [[NSTimer timerWithTimeInterval: 0.05
                                      target: self
                                    selector: @selector(_poll:)
                                    userInfo: nil
                                     repeats: YES] retain];
    for (NSString *mode in @[ NSDefaultRunLoopMode, NSModalPanelRunLoopMode, NSEventTrackingRunLoopMode ])
        [[NSRunLoop currentRunLoop] addTimer: _timer forMode: mode];
    // El temporizador retiene a este objeto hasta que llegue la respuesta.
    return self;
}

- (void) dealloc {
    [_handle release];
    [_completion release];
    [_timer release];
    [super dealloc];
}

- (void) _finishWithPaths: (NSArray *) paths {
    if (_connection == NULL)
        return;
    [[self retain] autorelease];
    [_timer invalidate];
    closeConnection(_connection);
    _connection = NULL;
    void (^completion)(NSArray *) = [_completion autorelease];
    _completion = nil;
    completion([paths count] ? paths : nil);
}

- (void) _poll: (NSTimer *) timer {
    NSArray *paths = nil;
    if (_connection != NULL && readResponse(_connection, _handle, 0, &paths))
        [self _finishWithPaths: paths];
}

- (void) close {
    if (_connection == NULL)
        return;
    // Request.Close cierra el selector; la Response ya no llega.
    DBusMessage *call = dbus_message_new_method_call(PortalName, [_handle UTF8String], RequestInterface, "Close");
    dbus_connection_send(_connection, call, NULL);
    dbus_connection_flush(_connection);
    dbus_message_unref(call);
    [self _finishWithPaths: nil];
}

+ (X11FileChooser *) beginOpenWithTitle: (NSString *) title
                                 prompt: (NSString *) prompt
                                  types: (NSArray *) types
                              directory: (NSString *) directory
                               multiple: (BOOL) multiple
                            directories: (BOOL) directories
                                 parent: (Window) parent
                             completion: (void (^)(NSArray *paths)) completion
{
    NSString *folder = hostPathForDarlingPath(directory);
    NSString *handle = nil;
    DBusConnection *connection = sendRequest("OpenFile", title, parent, ^(DBusMessageIter *dict) {
        addBoolOption(dict, "multiple", multiple);
        addBoolOption(dict, "directory", directories);
        if ([prompt length])
            addStringOption(dict, "accept_label", prompt);
        if (!directories)
            addFilterOptions(dict, types);
        if (folder != nil)
            addPathOption(dict, "current_folder", folder);
    }, &handle);
    if (connection == NULL)
        return nil;
    return [[[self alloc] _initWithConnection: connection handle: handle completion: completion] autorelease];
}

+ (X11FileChooser *) beginSaveWithTitle: (NSString *) title
                                 prompt: (NSString *) prompt
                                  types: (NSArray *) types
                              directory: (NSString *) directory
                                   name: (NSString *) name
                                 parent: (Window) parent
                             completion: (void (^)(NSString *path)) completion
{
    NSString *folder = hostPathForDarlingPath(directory);
    NSString *handle = nil;
    DBusConnection *connection = sendRequest("SaveFile", title, parent, ^(DBusMessageIter *dict) {
        if ([prompt length])
            addStringOption(dict, "accept_label", prompt);
        addFilterOptions(dict, types);
        if ([name length])
            addStringOption(dict, "current_name", name);
        if (folder != nil)
            addPathOption(dict, "current_folder", folder);
    }, &handle);
    if (connection == NULL)
        return nil;
    void (^copia)(NSString *) = [[completion copy] autorelease];
    return [[[self alloc] _initWithConnection: connection handle: handle completion: ^(NSArray *paths) {
        copia([paths firstObject]);
    }] autorelease];
}

@end
