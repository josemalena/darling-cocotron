/* Copyright (c) 2006-2007 Christopher J. W. Lloyd <cjwl@objc.net>, 2008
Johannes Fortmann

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

#import <AppKit/NSApplication.h>
#import <objc/runtime.h>
#import <AppKit/NSDisplay.h>
#import <AppKit/NSRaise.h>
#import <AppKit/NSSavePanel.h>
#import <AppKit/NSView.h>

@interface NSSavePanel (OpcionesDelPanel)
- (void) _setPanelOption: (id) value forKey: (NSString *) key;
- (id) _panelOptionForKey: (NSString *) key;
@end

@implementation NSSavePanel

@synthesize showsHiddenFiles=_showsHiddenFiles;

- (id) resetToDefaultValues {
    _dialogTitle = @"Save";
    _nameFieldStringValue = @"";
    _filename = @"";
    // Fork: como en macOS, arranca en la última carpeta usada en esta app
    // (la guardan NSDocument y el backend al elegir); si no hay, en el home.
    NSString *ultima = [[NSUserDefaults standardUserDefaults]
            stringForKey: @"NSNavLastRootDirectory"];
    BOOL esCarpeta = NO;
    if (ultima == nil ||
        ![[NSFileManager defaultManager] fileExistsAtPath: ultima
                                              isDirectory: &esCarpeta] ||
        !esCarpeta)
        ultima = NSHomeDirectory();
    _directory = [ultima copy];
    _requiredFileType = @"";
    _treatsFilePackagesAsDirectories = NO;
    _accessoryView = nil;
    _showsHiddenFiles = false;
    return self;
}

static NSSavePanel *_newPanel = nil;

+ (void) set_newPanel: (NSSavePanel *) newPanel {
    _newPanel = newPanel;
}

+ (NSSavePanel *) savePanel {
    if ([[NSDisplay currentDisplay] implementsCustomPanelForClass: self]) {
        _newPanel = [[self alloc]
                initWithContentRect: NSMakeRect(0, 0, 1, 1)
                          styleMask: NSTitledWindowMask | NSResizableWindowMask
                            backing: NSBackingStoreBuffered
                              defer: YES];
    } else {
        [NSBundle loadNibNamed: @"NSSavePanel" owner: self];
    }
    // FIXME: release it?
    return [_newPanel resetToDefaultValues];
}

- init {
    [self release];
    return [[NSSavePanel savePanel] retain];
}

- (void) dealloc {
    [_dialogTitle release];
    [_nameFieldStringValue release];
    [_filename release];
    [_directory release];
    [_requiredFileType release];
    [_accessoryView release];
    [super dealloc];
}

- (void) _setFilename: (NSString *) filename {
    @synchronized(self) {
        if (filename != _filename) {
            [_filename release];
            _filename = [filename copy];
            if (_filename == nil) {
                _filename = @"";
            }
        }
    }
}

- (NSURL *) URL {
    return [NSURL fileURLWithPath: [self filename]];
}

- (NSString *) filename {
    id ret = nil;
    @synchronized(self) {
        ret = [[_filename copy] autorelease];
    }
    return ret;
}

- (NSString *) nameFieldStringValue {
    id ret = [_nameFieldStringValue copy];
    return ret;
}

- (void) setNameFieldStringValue: (NSString *) value {
    [_nameFieldStringValue release];
    _nameFieldStringValue = [value copy];

    if (_nameFieldStringValue == nil) {
        _nameFieldStringValue = @"";
    }
}

- (IBAction) _selectFile: (id) sender {
    NSURL *url = [_outlineView itemAtRow: [_outlineView selectedRow]];
    [self _setFilename: [url path]];

    [NSApp stopModalWithCode: NSOKButton];
}

- (IBAction) _cancel: (id) sender {
    [NSApp stopModalWithCode: NSCancelButton];
}

// Fork: con el selector del sistema (que ya es modal) alcanza con correrlo y
// avisar al terminar. Sirve también para NSOpenPanel.
// Fork: con el selector del sistema, vuelve enseguida y el bloque llega
// cuando el usuario escoge o cancela, como en macOS. Sin él, como antes.
- (void) beginWithCompletionHandler: (void (^)(NSModalResponse result)) handler {
    NSDisplay *display = [NSDisplay currentDisplay];
    if ([display implementsCustomPanelForClass: [self class]]) {
        void (^avisar)(NSModalResponse) = [[handler copy] autorelease];
        id pedido = [display beginPanel: self completionHandler: ^(NSModalResponse result) {
            [self _setPanelOption: nil forKey: @"pedido"];
            if (avisar)
                avisar(result);
        }];
        if (pedido != nil) {
            [self _setPanelOption: pedido forKey: @"pedido"];
            return;
        }
    }
    NSModalResponse result = [self runModal];
    if (handler)
        handler(result);
}

// Fork: desde la app, cancel: cierra el selector del sistema si está abierto.
- (void) cancel: (id) sender {
    id pedido = [self _panelOptionForKey: @"pedido"];
    if (pedido != nil)
        [pedido close];
    else
        [self _cancel: sender];
}

// ok: no puede escoger por el usuario en el selector de otro proceso.
- (void) ok: (id) sender {
    if ([self _panelOptionForKey: @"pedido"] == nil)
        [self _selectFile: sender];
}

// Fork: como hoja de la ventana; el selector del sistema sale encima de ella.
// La madre queda anotada para que el portal la use de padre (si no, toma la
// ventana key, que puede ser otra).
- (void) beginSheetModalForWindow: (NSWindow *) window
                completionHandler: (void (^)(NSModalResponse result)) handler
{
    [self _setPanelOption: window forKey: @"sheetWindow"];
    [self beginWithCompletionHandler: handler];
    [self _setPanelOption: nil forKey: @"sheetWindow"];
}

- (NSInteger) runModalForDirectory: (NSString *) directory
                              file: (NSString *) file
{
    [self _setFilename: file];
    [self setDirectory: directory];

    return [self runModal];
}

- (NSInteger) runModal {
    NSInteger res;
    if ([[NSDisplay currentDisplay]
                implementsCustomPanelForClass: [self class]]) {
        res = [[NSDisplay currentDisplay] savePanel: self
                               runModalForDirectory: [self directory]
                                               file: [self filename]];
    } else {
        res = [NSApp runModalForWindow: self];
        [self close];
    }
    return res;
}

- (NSString *) directory {
    return _directory;
}

- (BOOL) treatsFilePackagesAsDirectories {
    return _treatsFilePackagesAsDirectories;
}

- (NSView *) accessoryView {
    return _accessoryView;
}

- (void) setTitle: (NSString *) title {
    title = [title copy];
    [_dialogTitle release];
    _dialogTitle = title;
}

- (void) setDirectory: (NSString *) directory {
    directory = [directory copy];
    [_directory release];
    _directory = directory;
}

- (void) setDirectoryURL: (NSURL *) url {
    [self setDirectory: [url path]];
}

- (NSURL *) directoryURL {
    return [NSURL fileURLWithPath: [self directory]];
}

- (void) setRequiredFileType: (NSString *) type {
    @synchronized(self) {
        type = [type copy];
        [_requiredFileType release];
        _requiredFileType = type;
    }
}

- (NSString *) requiredFileType {
    id ret = nil;
    @synchronized(self) {
        ret = [[_requiredFileType copy] autorelease];
    }
    return ret;
}

- (void) setMessage: (NSString *) message; {
    @synchronized(self) {
        if (_message != message) {
            [_message release];
            _message = [message copy];
        }
    }
}

- (NSString *) message; {
    id ret = nil;
    @synchronized(self) {
        ret = [[_message copy] autorelease];
    }
    return ret;
}

- (void) setPrompt: (NSString *) prompt; {
    @synchronized(self) {
        if (_prompt != prompt) {
            [_prompt release];
            _prompt = [prompt copy];
        }
    }
}

- (NSString *) prompt; {
    id ret = nil;
    @synchronized(self) {
        ret = [[_prompt copy] autorelease];
    }
    return ret;
}

- (void) setTreatsFilePackagesAsDirectories: (BOOL) flag {
    _treatsFilePackagesAsDirectories = flag;
}

- (void) setAccessoryView: (NSView *) view {
    view = [view retain];
    [_accessoryView release];
    _accessoryView = view;
}

- (void) setCanCreateDirectories: (BOOL) value {
    [self _setPanelOption: [NSNumber numberWithBool: value] forKey: @"canCreateDirectories"];
}

- (BOOL) canCreateDirectories {
    id valor = [self _panelOptionForKey: @"canCreateDirectories"];
    return valor ? [valor boolValue] : YES;
}

- (void) setAllowedFileTypes: (NSArray *) value {
    [_allowedFileTypes release];
    _allowedFileTypes = [value copy];
}

- (NSArray *) allowedFileTypes {
    return [[_allowedFileTypes copy] autorelease];
}

- (void) setAllowsOtherFileTypes: (BOOL) value {
    [self _setPanelOption: [NSNumber numberWithBool: value] forKey: @"allowsOtherFileTypes"];
}

- (BOOL) allowsOtherFileTypes {
    return [[self _panelOptionForKey: @"allowsOtherFileTypes"] boolValue];
}

- (void) beginSheetForDirectory: (NSString *) path
                           file: (NSString *) name
                 modalForWindow: (NSWindow *) docWindow
                  modalDelegate: (id) modalDelegate
                 didEndSelector: (SEL) didEndSelector
                    contextInfo: (void *) contextInfo
{
    id inv = [NSInvocation
            invocationWithMethodSignature:
                    [self methodSignatureForSelector: @selector
                            (_background_beginSheetForDirectory:
                                                           file:modalForWindow
                                                               :modalDelegate
                                                               :didEndSelector
                                                               :contextInfo:)]];
    [inv setTarget: self];
    [inv setSelector: @selector
            (_background_beginSheetForDirectory:
                                           file:modalForWindow:modalDelegate
                                               :didEndSelector:contextInfo:)];
    [inv setArgument: &path atIndex: 2];
    [inv setArgument: &name atIndex: 3];
    [inv setArgument: &docWindow atIndex: 4];
    [inv setArgument: &modalDelegate atIndex: 5];
    [inv setArgument: &didEndSelector atIndex: 6];
    [inv setArgument: &contextInfo atIndex: 7];
    [inv retainArguments];
    [inv performSelectorInBackground: @selector(invoke) withObject: nil];
}

- (void) _selector_savePanelDidEnd: (NSSavePanel *) sheet
                        returnCode: (int) returnCode
                       contextInfo: (void *) contextInfo;
{
}

- (void) _background_beginSheetForDirectory: (NSString *) path
                                       file: (NSString *) name
                             modalForWindow: (NSWindow *) docWindow
                              modalDelegate: (id) modalDelegate
                             didEndSelector: (SEL) didEndSelector
                                contextInfo: (void *) contextInfo
{
    id pool = [NSAutoreleasePool new];
    int ret = [self runModalForDirectory: path file: name];

    id inv = [NSInvocation
            invocationWithMethodSignature:
                    [self methodSignatureForSelector: @selector
                            (_selector_savePanelDidEnd:
                                            returnCode:contextInfo:)]];

    [inv setTarget: modalDelegate];
    [inv setSelector: didEndSelector];
    [inv setArgument: &self atIndex: 2];
    [inv setArgument: &ret atIndex: 3];
    [inv setArgument: &contextInfo atIndex: 4];
    [inv retainArguments];

    [inv performSelectorOnMainThread: @selector(invoke)
                          withObject: nil
                       waitUntilDone: YES];
    [pool release];
}

// Fork: lo de 10.x que no tiene ivar en Cocotron se guarda como objeto
// asociado. El selector de Fynder no tiene vista accesoria ni etiquetas, así
// que esas solo se guardan.
static char NSSavePanelOpciones;

- (NSMutableDictionary *) _panelOptions {
    NSMutableDictionary *opciones = objc_getAssociatedObject(self, &NSSavePanelOpciones);
    if (opciones == nil) {
        opciones = [NSMutableDictionary dictionary];
        objc_setAssociatedObject(self, &NSSavePanelOpciones, opciones, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    return opciones;
}

- (void) _setPanelOption: (id) value forKey: (NSString *) key {
    if (value == nil)
        [[self _panelOptions] removeObjectForKey: key];
    else
        [[self _panelOptions] setObject: value forKey: key];
}

- (id) _panelOptionForKey: (NSString *) key {
    return [[self _panelOptions] objectForKey: key];
}

- (NSWindow *) _sheetWindow {
    return [self _panelOptionForKey: @"sheetWindow"];
}

// allowedContentTypes son UTType (macOS 11): al selector le llegan como
// extensiones, igual que allowedFileTypes.
- (void) setAllowedContentTypes: (NSArray *) types {
    [self _setPanelOption: [[types copy] autorelease] forKey: @"allowedContentTypes"];
    NSMutableArray *extensiones = [NSMutableArray array];
    for (id tipo in types) {
        NSDictionary *tags = [tipo respondsToSelector: @selector(tags)] ? [tipo tags] : nil;
        NSArray *todas = [tags objectForKey: @"public.filename-extension"];
        if ([todas count])
            [extensiones addObjectsFromArray: todas];
        else if ([tipo respondsToSelector: @selector(identifier)])
            [extensiones addObject: [tipo identifier]];
    }
    [self setAllowedFileTypes: [extensiones count] ? extensiones : nil];
}

- (NSArray *) allowedContentTypes {
    return [self _panelOptionForKey: @"allowedContentTypes"] ?: [NSArray array];
}

- (void) setNameFieldLabel: (NSString *) label {
    [self _setPanelOption: [[label copy] autorelease] forKey: @"nameFieldLabel"];
}

- (NSString *) nameFieldLabel {
    return [self _panelOptionForKey: @"nameFieldLabel"] ?: @"Save As:";
}

- (void) setCanSelectHiddenExtension: (BOOL) value {
    [self _setPanelOption: [NSNumber numberWithBool: value] forKey: @"canSelectHiddenExtension"];
}

- (BOOL) canSelectHiddenExtension {
    return [[self _panelOptionForKey: @"canSelectHiddenExtension"] boolValue];
}

- (void) setExtensionHidden: (BOOL) value {
    [self _setPanelOption: [NSNumber numberWithBool: value] forKey: @"extensionHidden"];
}

- (BOOL) isExtensionHidden {
    return [[self _panelOptionForKey: @"extensionHidden"] boolValue];
}

- (void) setShowsTagField: (BOOL) value {
    [self _setPanelOption: [NSNumber numberWithBool: value] forKey: @"showsTagField"];
}

- (BOOL) showsTagField {
    return [[self _panelOptionForKey: @"showsTagField"] boolValue];
}

- (void) setTagNames: (NSArray *) names {
    [self _setPanelOption: [[names copy] autorelease] forKey: @"tagNames"];
}

- (NSArray *) tagNames {
    return [self _panelOptionForKey: @"tagNames"];
}

// El selector de Fynder siempre sale completo, con el navegador de archivos.
- (BOOL) isExpanded {
    return YES;
}

- (void) setAccessoryViewDisclosed: (BOOL) value {
    [self _setPanelOption: [NSNumber numberWithBool: value] forKey: @"accessoryViewDisclosed"];
}

- (BOOL) isAccessoryViewDisclosed {
    return [[self _panelOptionForKey: @"accessoryViewDisclosed"] boolValue];
}

@end
