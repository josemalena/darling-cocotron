// Fork: teclas de los botones de NSAlert, como las describe la documentación de -[NSAlert addButtonWithTitle:]:
// el primer botón responde a Intro, el que se titula «Cancel» a Escape, y el que se titula «Don't Save» a ⌘D si no
// es el primero. Una tecla que puso la app no se toca. Se compila sin ARC.
#import <AppKit/AppKit.h>
#include <stdio.h>

static int fallos;

static void espera(BOOL condicion, const char *que) {
    printf("%s %s\n", condicion ? "PASS" : "FAIL", que);
    if (!condicion)
        fallos++;
}

static NSEvent *tecla(NSString *letras, NSUInteger banderas, NSWindow *ventana) {
    return [NSEvent keyEventWithType: NSKeyDown
                            location: NSZeroPoint
                       modifierFlags: banderas
                           timestamp: 0
                        windowNumber: [ventana windowNumber]
                             context: nil
                          characters: letras
         charactersIgnoringModifiers: letras
                           isARepeat: NO
                             keyCode: 0];
}

// Corre la alerta como modal y le manda la tecla; devuelve el código con el que cerró, o -1 si no cerró.
static NSInteger corre(NSAlert *alerta, NSString *letras, NSUInteger banderas) {
    __block NSInteger codigo = -1;
    [alerta layout];
    NSWindow *ventana = [alerta window];
    NSTimer *pulsa = [NSTimer timerWithTimeInterval: 0.3 repeats: NO block: ^(NSTimer *t) {
        [NSApp postEvent: tecla(letras, banderas, ventana) atStart: NO];
    }];
    NSTimer *limite = [NSTimer timerWithTimeInterval: 2 repeats: NO block: ^(NSTimer *t) { [NSApp abortModal]; }];
    [[NSRunLoop currentRunLoop] addTimer: pulsa forMode: NSModalPanelRunLoopMode];
    [[NSRunLoop currentRunLoop] addTimer: limite forMode: NSModalPanelRunLoopMode];
    codigo = [alerta runModal];
    [limite invalidate];
    return codigo;
}

static NSAlert *alerta(NSArray *titulos) {
    NSAlert *a = [[[NSAlert alloc] init] autorelease];
    [a setMessageText: @"Mensaje"];
    for (NSString *t in titulos)
        [a addButtonWithTitle: t];
    return a;
}

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        NSArray *tres = @[ @"Save", @"Cancel", @"Don\u2019t Save" ];
        espera(corre(alerta(tres), @"\r", 0) == NSAlertFirstButtonReturn, "Intro pulsa el primero");
        espera(corre(alerta(tres), @"\033", 0) == NSAlertSecondButtonReturn, "Escape pulsa Cancel");
        espera(corre(alerta(tres), @"d", NSCommandKeyMask) == NSAlertThirdButtonReturn, "Cmd-D pulsa Don't Save");
        espera(corre(alerta(@[ @"OK", @"Cancel" ]), @"\033", 0) == NSAlertSecondButtonReturn, "Escape con dos botones");

        NSAlert *propia = alerta(tres);
        [[[propia buttons] objectAtIndex: 1] setKeyEquivalent: @"n"];
        [propia layout];
        espera([[[[propia buttons] objectAtIndex: 1] keyEquivalent] isEqual: @"n"], "la tecla de la app se respeta");

        NSAlert *primero = alerta(@[ @"Cancel", @"Borrar" ]);
        [primero layout];
        espera([[[[primero buttons] objectAtIndex: 0] keyEquivalent] isEqual: @"\r"], "Cancel de primero conserva Intro");
    }
    return fallos != 0;
}
