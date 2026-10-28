/* Copyright (c) 2006-2007 Christopher J. W. Lloyd
                 2009 Markus Hitter <mah@jump-ing.de>

Permission is hereby granted, free of charge, to any person obtaining a copy of
this software and associated documentation files (the "Software"), to deal in
the Software without restriction, including without limitation the rights to
use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of
the Software, and to permit persons to whom the Software is furnished to do so,
subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS
FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR
COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER
IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN
CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */

#include <LaunchServices/LaunchServices.h>
#import <AppKit/NSApplication.h>
#import <AppKit/NSDocument.h>
#import <AppKit/NSDocumentController.h>
#import <AppKit/NSMenu.h>
#import <AppKit/NSMenuItem.h>
#import <AppKit/NSOpenPanel.h>
#import <AppKit/NSRaise.h>
#import <AppKit/NSWindowController.h>
#import <objc/runtime.h>

@interface _NSUnsupportedDocument : NSObject

- (instancetype) initWithType: (NSString *) type error: (NSError **) error;
- (instancetype) initWithContentsOfURL: (NSURL *) url
                                ofType: (NSString *) typeName
                                 error: (NSError *_Nullable *) outError;
- (id) initWithContentsOfURL: (NSURL *) url ofType: (NSString *) typeName;
- (id) initWithContentsOfFile: (NSString *) absolutePath
                       ofType: (NSString *) typeName;

@end

@implementation _NSUnsupportedDocument

- (instancetype) initWithType: (NSString *) type error: (NSError **) error {
    *error = [NSError errorWithDomain: NSCocoaErrorDomain
                                 code: NSFeatureUnsupportedError
                             userInfo: nil];
    [self release];
    return nil;
}

- (instancetype) initWithContentsOfURL: (NSURL *) url
                                ofType: (NSString *) typeName
                                 error: (NSError *_Nullable *) outError
{

    if (outError) {
        *outError = [NSError errorWithDomain: NSCocoaErrorDomain
                                        code: NSFeatureUnsupportedError
                                    userInfo: nil];
    }

    [self release];
    return nil;
}

- (id) initWithContentsOfURL: (NSURL *) url ofType: (NSString *) typeName {
    [self release];
    return nil;
}

- (id) initWithContentsOfFile: (NSString *) absolutePath
                       ofType: (NSString *) typeName
{
    [self release];
    return nil;
}

@end

@interface NSDocument (private)
- (void) _setUntitledNumber: (int) number;
@end

@interface NSDocumentController (forward)
- (void) _updateRecentDocumentsMenu;
@end

@interface NSMenu (private)
- (NSMenu *) _menuWithName: (NSString *) name;
@end

@implementation NSDocumentController

static NSDocumentController *shared = nil;

+ sharedDocumentController {
    if (shared == nil) {
        // NOTE: it is important that this is `self` and not `NSDocumentController` directly;
        //       Xcode subclasses NSDocumentController and invokes this class method on said subclass,
        //       expecting the shared controller to be allocated as that subclass instead of `NSDocumentController`.
        shared = [[self alloc] init];
        [shared _updateRecentDocumentsMenu];
    }

    return shared;
}

- init {
    if (shared == nil)
        shared = self;

    _documents = [NSMutableArray new];
    _fileTypes = [[[[NSBundle mainBundle] infoDictionary]
            objectForKey: @"CFBundleDocumentTypes"] retain];
    _autosavingDelay = 0;
    return self;
}

- (void) dealloc {
    [_documents release];
    [_fileTypes release];
    [super dealloc];
}

- initWithCoder: (NSCoder *) coder {
    NSUnimplementedMethod();
    return nil;
}

- (void) encodeWithCoder: (NSCoder *) coder {
    NSUnimplementedMethod();
}

- (NSString *) defaultType {
    if ([_fileTypes count] == 0)
        return nil;

    return [(NSDictionary *) [_fileTypes objectAtIndex: 0]
            objectForKey: @"CFBundleTypeName"];
}

- (NSArray *) documentClassNames {
    NSMutableSet *result = [NSMutableSet set];
    int i, count = [_fileTypes count];

    for (i = 0; i < count; i++)
        [result addObject: [(NSDictionary *) [_fileTypes objectAtIndex: i]
                                   objectForKey: @"NSDocumentClass"]];

    return [result allObjects];
}

- (NSTimeInterval) autosavingDelay {
    return _autosavingDelay;
}

- (NSDictionary *) _infoForType: (NSString *) type {
    int i, count = [_fileTypes count];

    for (i = 0; i < count; i++) {
        NSDictionary *check = [_fileTypes objectAtIndex: i];
        NSString *name = [check objectForKey: @"CFBundleTypeName"];

        if ([name isEqualToString: type])
            return check;
    }
    return nil;
}

- (NSString *) displayNameForType: (NSString *) type {
    NSDictionary *info = [self _infoForType: type];
    NSString *result = [info objectForKey: @"CFBundleTypeName"];

    return (result == nil) ? type : result;
}

- (Class) documentClassForType: (NSString *) type {
    NSString *result = nil;
    for (NSDictionary *fileType in _fileTypes) {
        // Fork: desde 10.5 un tipo es su nombre (CFBundleTypeName) o un UTI de
        // LSItemContentTypes («public.rtf»); TextEdit usa el UTI y, sin esto,
        // no encontraba su clase y no abría el documento sin título.
        if ([type isEqualToString: [fileType objectForKey: @"CFBundleTypeName"]] ||
            [[fileType objectForKey: @"LSItemContentTypes"] containsObject: type]) {
            result = [fileType objectForKey: @"NSDocumentClass"];
            break;
        }
    }

    return (result == nil) ? nil : NSClassFromString(result);
}

- (NSArray *) fileExtensionsFromType: (NSString *) type {
    NSDictionary *info = [self _infoForType: type];
    NSArray *result = [info objectForKey: @"CFBundleTypeExtensions"];

    // Fork: el tipo también puede ser un UTI de LSItemContentTypes. Si la app
    // no declara extensiones, salen las del UTI, como en macOS.
    if (result == nil && type != nil) {
        for (NSDictionary *fileType in _fileTypes)
            if ([[fileType objectForKey: @"LSItemContentTypes"] containsObject: type]) {
                result = [fileType objectForKey: @"CFBundleTypeExtensions"];
                break;
            }
        if (result == nil)
            result = [(NSArray *) UTTypeCopyAllTagsWithClass(
                    (CFStringRef) type, kUTTagClassFilenameExtension) autorelease];
    }
    return result;
}

- (NSArray *) _allFileExtensions {
    NSMutableSet *set = [NSMutableSet set];
    int i, count = [_fileTypes count];

    for (i = 0; i < count; i++) {
        NSArray *add = [(NSDictionary *) [_fileTypes objectAtIndex: i]
                objectForKey: @"CFBundleTypeExtensions"];
        [set addObjectsFromArray: add];
    }

    return [set allObjects];
}

- (NSString *) typeFromFileExtension: (NSString *) extension {
    extension = [extension lowercaseString];
    for (NSDictionary *fileType in _fileTypes)
        for (NSString *name in
             [fileType objectForKey: @"CFBundleTypeExtensions"]) {
            if ([[name lowercaseString] isEqual: extension] ||
                [name isEqual: @"*"])
                return [fileType objectForKey: @"CFBundleTypeName"];
        }

    return nil;
}

- (void) setAutosavingDelay: (NSTimeInterval) value {
    _autosavingDelay = value;

    NSUnimplementedMethod();
}

- (NSArray *) documents {
    return _documents;
}

- (void) addDocument: (NSDocument *) document {
    [_documents addObject: document];
}

- (void) removeDocument: (NSDocument *) document {
    [_documents removeObjectIdenticalTo: document];
}

- documentForURL: (NSURL *) url {
    int i, count = [_documents count];

    for (i = 0; i < count; i++) {
        NSDocument *document = [_documents objectAtIndex: i];
        NSURL *check = [document fileURL];

        if (check != nil && [check isEqual: url])
            return document;
    }

    return nil;
}

- currentDocument {
    return [[[NSApp mainWindow] windowController] document];
}

- (NSString *) currentDirectory {
    NSDocument *current = [self currentDocument];
    NSURL *url = [current fileURL];

    if (url != nil && [url isFileURL]) {
        NSString *check = [[url path] stringByDeletingLastPathComponent];
        BOOL isDirectory;

        if ([[NSFileManager defaultManager] fileExistsAtPath: check
                                                 isDirectory: &isDirectory])
            if (isDirectory)
                return check;
    }

    NSString *lastOpenPanelDirectory = [[NSUserDefaults standardUserDefaults]
            stringForKey: @"NSNavLastRootDirectory"];
    if (lastOpenPanelDirectory != nil)
        return lastOpenPanelDirectory;

    return NSHomeDirectory();
}

- (BOOL) hasEditedDocuments {
    int count = [_documents count];

    while (--count)
        if ([[_documents objectAtIndex: count] isDocumentEdited])
            return YES;

    return NO;
}

- documentForWindow: (NSWindow *) window {
    return [[window windowController] document];
}

- (NSString *) typeForContentsOfURL: (NSURL *) url error: (NSError **) error {
    if (![url isFileURL])
        return nil;

    NSString *extension = [[url path] pathExtension];
    if (extension == nil)
        return nil;

    NSString *UTI;

    BOOL success = [url getResourceValue: &UTI
                                  forKey: NSURLTypeIdentifierKey
                                   error: error];
    if (!success) {
        return nil;
    }

    // Fork: desde 10.5, si la app declara LSItemContentTypes el tipo de un
    // documento es el UTI y no CFBundleTypeName. TextEdit compara el tipo con
    // «public.plain-text»; con «NSStringPboardType» rechazaba el .txt y salía
    // «Can't open file».
    for(NSDictionary *fileType in _fileTypes) {
        if ([[fileType objectForKey: @"LSItemContentTypes"] containsObject: UTI]) {
            return UTI;
        }
    }
    return [self typeFromFileExtension: extension];
}

- makeDocumentWithContentsOfFile: (NSString *) path ofType: (NSString *) type {
    id result;
    Class class = [self documentClassForType: type];

    result = [[[class alloc] initWithContentsOfFile: path
                                             ofType: type] autorelease];

    return result;
}

- makeDocumentWithContentsOfURL: (NSURL *) url
                         ofType: (NSString *) type
                          error: (NSError **) error
{
    id result;
    Class class = [self documentClassForType: type];

    result = [[[class alloc] initWithContentsOfURL: url
                                            ofType: type] autorelease];
    return result;
}

- makeDocumentForURL: (NSURL *) url
        withContentsOfURL: (NSURL *) contentsURL
                   ofType: (NSString *) type
                    error: (NSError **) error
{
    id result = nil;
    Class class = [self documentClassForType: type];

    result = [[[class alloc] initForURL: url
                      withContentsOfURL: contentsURL
                                 ofType: type
                                  error: error] autorelease];

    return result;
}

- (id) makeUntitledDocumentOfType: (NSString *) type {
    static int nextUntitledNumber = 1;
    id result = nil;
    Class class = [self documentClassForType: type];

    NSError *error = nil;
    result = [[[class alloc] initWithType: type error: &error] autorelease];
    if (result)
        [result _setUntitledNumber: nextUntitledNumber++];
    else
        [self presentError: error];

    return result;
}

- (id) makeUntitledDocumentOfType: (NSString *) type
                            error: (NSError **) outError
{
    /* Cocoa documentation says:
         "For backward binary compatibility with Mac OS X v10.3 and earlier,
          the default implementation of this method instead invokes
       makeUntitledDocumentOfType: if it is overridden." Hence we need to check
       if this class is a subclass that has this method overridden.
    */
    IMP mine = [NSDocumentController
            instanceMethodForSelector: @selector(makeUntitledDocumentOfType:)];
    IMP theirs =
            [self methodForSelector: @selector(makeUntitledDocumentOfType:)];
    if (mine != theirs) {
        return [self makeUntitledDocumentOfType: type];
    }

    static int nextUntitledNumber = 1;
    id result = nil;
    Class class = [self documentClassForType: type];

    NSError *error = nil;
    result = [[[class alloc] initWithType: type error: &error] autorelease];
    if (result)
        [result _setUntitledNumber: nextUntitledNumber++];
    else {
        if (outError)
            *outError = error;
        else
            [self presentError: error];
    }

    return result;
}

- openUntitledDocumentOfType: (NSString *) type display: (BOOL) display {
    NSDocument *result = [self makeUntitledDocumentOfType: type error: NULL];

    if (result != nil)
        [self addDocument: result];

    [result makeWindowControllers];

    if (display)
        [result showWindows];

    return result;
}

- openUntitledDocumentAndDisplay: (BOOL) display error: (NSError **) error {
    NSString *type = [self defaultType];
    /* Cocoa documentation says:
         "For backward binary compatibility with Mac OS X v10.3 and earlier,
          the default implementation of this method instead invokes
       openUntitledDocumentOfType:display: if it is overridden." Hence we need
       to check if this class is a subclass that has this method overridden.
    */
    IMP mine = [NSDocumentController instanceMethodForSelector: @selector
                                     (openUntitledDocumentOfType:display:)];
    IMP theirs = [self
            methodForSelector: @selector(openUntitledDocumentOfType:display:)];
    if (mine != theirs) {
        return [self openUntitledDocumentOfType: type display: display];
    }

    NSDocument *result = [self makeUntitledDocumentOfType: type error: error];

    if (result != nil)
        [self addDocument: result];

    [result makeWindowControllers];

    if (display)
        [result showWindows];

    return result;
}

- openDocumentWithContentsOfFile: (NSString *) path display: (BOOL) display {
    NSString *extension = [path pathExtension];
    NSString *type = [self typeFromFileExtension: extension];
    NSDocument *result = [self makeDocumentWithContentsOfFile: path
                                                       ofType: type];

    if (result != nil)
        [self addDocument: result];

    [result makeWindowControllers];

    if (display)
        [result showWindows];

    [self noteNewRecentDocument: result];

    return result;
}

- openDocumentWithContentsOfURL: (NSURL *) url
                        display: (BOOL) display
                          error: (NSError **) error
{
    IMP mine = [NSDocumentController instanceMethodForSelector: @selector
                                     (openDocumentWithContentsOfFile:display:)];
    IMP theirs = [self methodForSelector: @selector
                       (openDocumentWithContentsOfFile:display:)];

    if ([url isFileURL] && mine != theirs)
        return [self openDocumentWithContentsOfFile: [url path]
                                            display: display];
    else {
        NSDocument *result = [self documentForURL: url];

        if (result == nil) {
            NSError *type_error = nil;
            NSString *type = [self typeForContentsOfURL: url
                                                  error: &type_error];

            if (type_error) {
                if (error) {
                    *error = type_error;
                }
                return result;
            }

            result = [self makeDocumentWithContentsOfURL: url
                                                  ofType: type
                                                   error: error];
            if (result != nil) {
                [self addDocument: result];
                [self noteNewRecentDocument: result];
                // Fork: como en macOS, las ventanas solo con display:YES.
                // Con display:NO las crea la app (TextEdit lo hace), o le
                // pasa al documento la ventana del «Untitled» vacío.
                if (display)
                    [result makeWindowControllers];
            }
        }
        if (display)
            [result showWindows];

        return result;
    }
}

- (BOOL) reopenDocumentForURL: (NSURL *) url
            withContentsOfURL: (NSURL *) contentsUL
                        error: (NSError **) error
{
    NSUnimplementedMethod();
    return 0;
}

- (void) _closeDocumentsStartingWith: (NSDocument *) document
                         shouldClose: (BOOL) shouldClose
                     closeAllContext: (NSDictionary *) context
{
    // This is a recursive callback method. Start it by passing in a document of
    // nil.
    void (*delegateMethod)(id, SEL, id, BOOL, void *);

    if (shouldClose) {
        [document close];
        if ([_documents count] > 0) {
            [[_documents lastObject]
                    canCloseDocumentWithDelegate: self
                             shouldCloseSelector: @selector
                             (_closeDocumentsStartingWith:
                                              shouldClose:closeAllContext:)
                                     contextInfo: context];
            return;
        }
    }

    // Inform our closeAllDocuments delegate of the results.
    id delegate = [context objectForKey: @"delegate"];
    SEL selector = NSSelectorFromString([context objectForKey: @"selector"]);
    void *info = [[context objectForKey: @"contextInfo"] pointerValue];
    [context release];
    if ([delegate respondsToSelector: selector]) {
        void (*delegateMethod)(id, SEL, id, BOOL, void *);
        delegateMethod =
                (void (*)(id, SEL, id, BOOL,
                          void *)) [delegate methodForSelector: selector];
        delegateMethod(delegate, selector, self, ([_documents count] == 0),
                       info);
    }
}

- (void) closeAllDocumentsWithDelegate: delegate
                   didCloseAllSelector: (SEL) selector
                           contextInfo: (void *) info
{
    NSDictionary *closeAllContext = [[NSDictionary alloc]
            initWithObjectsAndKeys: delegate, @"delegate",
                                    NSStringFromSelector(selector), @"selector",
                                    [NSValue valueWithPointer: info],
                                    @"contextInfo", nil];
    [self _closeDocumentsStartingWith: nil
                          shouldClose: YES
                      closeAllContext: closeAllContext];
}

- (void) reviewUnsavedDocumentsWithAlertTitle: (NSString *) title
                                  cancellable: (BOOL) cancellable
                                     delegate: delegate
                         didReviewAllSelector: (SEL) selector
                                         info: (void *) info
{
    NSUnimplementedMethod();
}

- (NSError *) willPresentError: (NSError *) error {
    // do nothing
    return error;
}

- (BOOL) presentError: (NSError *) error {
    return [NSApp presentError: [self willPresentError: error]];
}

- (void) presentError: (NSError *) error
            modalForWindow: (NSWindow *) window
                  delegate: delegate
        didPresentSelector: (SEL) selector
               contextInfo: (void *) info
{
    [NSApp presentError: [self willPresentError: error]
                modalForWindow: window
                      delegate: delegate
            didPresentSelector: selector
                   contextInfo: info];
}

- (int) runModalOpenPanel: (NSOpenPanel *) openPanel
                 forTypes: (NSArray *) extensions
{
    int result = [openPanel runModalForDirectory: [self currentDirectory]
                                            file: nil
                                           types: extensions];
    if (result)
        [[NSUserDefaults standardUserDefaults]
                setObject: [openPanel directory]
                   forKey: @"NSNavLastRootDirectory"];
    return result;
}

- (NSOpenPanel *) _runOpenPanel {
    NSOpenPanel *openPanel = [NSOpenPanel openPanel];

    [openPanel setAllowsMultipleSelection: YES];

    if ([self runModalOpenPanel: openPanel
                       forTypes: [self _allFileExtensions]]) {
        return openPanel;
    }

    return nil;
}

- (NSArray *) fileNamesFromRunningOpenPanel {
    return [[self _runOpenPanel] filenames];
}

- (NSArray *) URLsFromRunningOpenPanel {
    return [[self _runOpenPanel] URLs];
}

- (NSMutableArray *) _recentDocumentPaths {
    NSFileManager *fileManager = [NSFileManager defaultManager];
    NSMutableArray *paths = [NSMutableArray
            arrayWithArray: [[NSUserDefaults standardUserDefaults]
                                    arrayForKey: @"NSRecentDocumentPaths"]];
    int i, count = [paths count];

    for (i = count - 1; i >= 0; i--)
        if (![fileManager fileExistsAtPath: [paths objectAtIndex: i]])
            [paths removeObjectAtIndex: i];

    if ([paths count] != count)
        [[NSUserDefaults standardUserDefaults]
                setObject: paths
                   forKey: @"NSRecentDocumentPaths"];

    return paths;
}

- (void) _openRecentDocument: sender {
    NSArray *paths = [self _recentDocumentPaths];
    NSMenuItem *item = sender;
    int tag = [item tag];

    if (tag >= 0 && tag < [paths count]) {
        NSError *error = nil;
        NSURL *url = [NSURL fileURLWithPath: [paths objectAtIndex: tag]];

        if (![self openDocumentWithContentsOfURL: url
                                         display: YES
                                           error: &error] ||
            error) {
            if ([url isFileURL]) {
                NSObject<NSApplicationDelegate> *appDelegate = [NSApp delegate];
                if ([appDelegate respondsToSelector: @selector(application:
                                                                 openFiles:)]) {
                    [appDelegate
                            application: NSApp
                              openFiles: [NSArray arrayWithObject: [url path]]];
                } else if ([appDelegate respondsToSelector: @selector
                                        (application:openFile:)]) {
                    [appDelegate application: NSApp openFile: [url path]];
                }
            }
        }
    }
}

- (void) _removeAllRecentDocumentsFromMenu: (NSMenu *) menu {
    int count = [[menu itemArray] count];

    while (--count >= 0) {
        NSMenuItem *check = [[menu itemArray] objectAtIndex: count];

        if (sel_isEqual([check action], @selector(_openRecentDocument:))) {
            [menu removeItemAtIndex: count];
        }
    }
}

- (void) _updateRecentDocumentsMenu {
    NSMenu *menu = [[NSApp mainMenu] _menuWithName: @"_NSRecentDocumentsMenu"];
    NSArray *array = [self _recentDocumentPaths];
    int i, j, count = [array count];
    NSMutableArray *lastPathArray = [[NSMutableArray alloc] init];

    [self _removeAllRecentDocumentsFromMenu: menu];

    if ([[menu itemArray] count] > 0) {
        if ([array count] == 0) {
            if ([[[menu itemArray] objectAtIndex: 0] isSeparatorItem])
                [menu removeItemAtIndex: 0];
        } else {
            if (![[[menu itemArray] objectAtIndex: 0] isSeparatorItem])
                [menu insertItem: [NSMenuItem separatorItem] atIndex: 0];
        }
    }

    // Shorten entries to the last path component, but not for then-duplicates.
    for (i = 0; i < count; i++) {
        NSString *lastPath =
                [(NSString *) [array objectAtIndex: i] lastPathComponent];
        NSInteger occurences = 0;

        for (j = 0; j < count; j++) {
            if ([[(NSString *) [array objectAtIndex: j] lastPathComponent]
                        isEqualToString: lastPath])
                occurences++;
        }
        if (occurences > 1)
            [lastPathArray addObject: [array objectAtIndex: i]];
        else
            [lastPathArray addObject: lastPath];
    }

    while (--count >= 0) {
        NSString *path = [lastPathArray objectAtIndex: count];
        NSMenuItem *item = [[[NSMenuItem alloc]
                initWithTitle: path
                       action: @selector(_openRecentDocument:)
                keyEquivalent: nil] autorelease];

        [item setTag: count];
        [menu insertItem: item atIndex: 0];
    }
    [lastPathArray release];
}

- (NSArray *) recentDocumentURLs {
    NSArray *paths = [self _recentDocumentPaths];
    int i, count = [paths count];
    NSMutableArray *result = [NSMutableArray arrayWithCapacity: count];

    for (i = 0; i < count; i++)
        [result addObject: [NSURL fileURLWithPath: [paths objectAtIndex: i]]];

    return result;
}

- (unsigned) maximumRecentDocumentCount {
    NSString *value = [[NSUserDefaults standardUserDefaults]
            stringForKey: @"NSRecentDocumentMaximum"];

    return (value == nil) ? 10 : [value intValue];
}

- (void) noteNewRecentDocumentURL: (NSURL *) url {
    NSString *path = [url path];
    NSMutableArray *array = [self _recentDocumentPaths];

    [array removeObject: path];
    [array insertObject: path atIndex: 0];

    while ([array count] > [self maximumRecentDocumentCount])
        [array removeLastObject];

    [[NSUserDefaults standardUserDefaults] setObject: array
                                              forKey: @"NSRecentDocumentPaths"];
    [self _updateRecentDocumentsMenu];
}

- (void) noteNewRecentDocument: (NSDocument *) document {
    NSURL *url = [document fileURL];

    if (url != nil)
        [self noteNewRecentDocumentURL: url];
}

- (void) clearRecentDocuments: sender {
    NSArray *array = [NSArray array];

    [[NSUserDefaults standardUserDefaults] setObject: array
                                              forKey: @"NSRecentDocumentPaths"];
    [self _updateRecentDocumentsMenu];
}

- (void) newDocument: sender {
    [self openUntitledDocumentAndDisplay: YES error: NULL];
}

// Fork: el camino de 10.8 en adelante, como en AppKit: openDocument: →
// beginOpenPanelWithCompletionHandler: → beginOpenPanel:forTypes:completionHandler:.
// Las apps sobreescriben este último (TextEdit lo hace y abre el panel con
// beginSheetModalForWindow:completionHandler:); antes Cocotron lo saltaba.
- (void) openDocument: sender {
    [self beginOpenPanelWithCompletionHandler: ^(NSArray *urls) {
        for (NSURL *url in urls) {
            NSError *error = nil;
            if ([self openDocumentWithContentsOfURL: url display: YES error: &error] == nil &&
                error != nil)
                [self presentError: error];
        }
    }];
}

- (void) beginOpenPanelWithCompletionHandler: (void (^)(NSArray *urls)) completionHandler {
    NSOpenPanel *openPanel = [NSOpenPanel openPanel];
    [openPanel setAllowsMultipleSelection: YES];
    if ([self currentDirectory] != nil)
        [openPanel setDirectory: [self currentDirectory]];
    [self beginOpenPanel: openPanel
                forTypes: [self _allFileExtensions]
       completionHandler: ^(NSInteger result) {
           if (completionHandler)
               completionHandler(result == NSOKButton ? [openPanel URLs] : nil);
       }];
}

- (void) beginOpenPanel: (NSOpenPanel *) openPanel
               forTypes: (NSArray *) types
      completionHandler: (void (^)(NSInteger result)) completionHandler
{
    [openPanel setAllowedFileTypes: types];
    [openPanel beginWithCompletionHandler: ^(NSModalResponse result) {
        if (result == NSOKButton && [openPanel directory] != nil)
            [[NSUserDefaults standardUserDefaults] setObject: [openPanel directory]
                                                      forKey: @"NSNavLastRootDirectory"];
        if (completionHandler)
            completionHandler(result);
    }];
}

- (void) saveAllDocuments: sender {
    int i, count = [_documents count];

    while (--count >= 0) {
        NSDocument *document = [_documents objectAtIndex: count];

        if ([document isDocumentEdited])
            [document saveDocument: sender];
    }
}

static BOOL actionIsDocumentController(SEL selector) {
    if (sel_isEqual(selector, @selector(saveAllDocuments:)))
        return YES;
    if (sel_isEqual(selector, @selector(openDocument:)))
        return YES;
    if (sel_isEqual(selector, @selector(newDocument:)))
        return YES;
    if (sel_isEqual(selector, @selector(clearRecentDocuments:)))
        return YES;
    if (sel_isEqual(selector, @selector(_openRecentDocument:)))
        return YES;

    return NO;
}

- (BOOL) validateMenuItem: (NSMenuItem *) item {
    return (actionIsDocumentController([item action]) ||
            [self respondsToSelector: [item action]]);
}

- (BOOL) validateUserInterfaceItem: (id<NSValidatedUserInterfaceItem>) item {
    return (actionIsDocumentController([item action]) ||
            [self respondsToSelector: [item action]]);
}

- (BOOL) application: sender openFile: (NSString *) path {
    NSError *error = nil;
    NSURL *url = [NSURL fileURLWithPath: path];
    NSDocument *document = [self openDocumentWithContentsOfURL: url
                                                       display: YES
                                                         error: &error];

    return (document != nil) ? YES : NO;
}

- (BOOL) closeAllDocuments {
    NSUnimplementedMethod();
    return NO;
}

- (BOOL) reviewUnsavedDocumentsWithAlertTitle: (NSString *) title
                                  cancellable: (BOOL) cancellable
{
    NSUnimplementedMethod();
    return 0;
}

@end
