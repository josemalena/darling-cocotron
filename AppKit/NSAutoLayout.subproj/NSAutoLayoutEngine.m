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

// Cómo se arma el sistema:
// - Cada vista que nombra alguna restricción, y sus antepasados hasta la raíz,
//   tiene cuatro variables: x, y (hacia abajo, desde la raíz), ancho y alto.
// - Las vistas con translatesAutoresizingMaskIntoConstraints quedan fijas a
//   su madre según su máscara de autoresizing, como en AppKit.
// - Las demás traen su tamaño intrínseco (hugging y compresión) si lo tienen.
// - Toda vista lleva «stays» muy débiles en su posición relativa y su tamaño
//   actuales, para que lo que el nib deja poco restringido no se desarme (en
//   AppKit sería un layout ambiguo).
// - Una obligatoria que choca se vuelve a poner con 999, como cuando AppKit
//   «rompe» una restricción, y se avisa una vez.

#import "NSAutoLayoutEngine.h"
#import "LayoutSolver.h"

#import <AppKit/NSLayoutConstraint.h>
#import <AppKit/NSView.h>
#import <AppKit/NSWindow.h>
#import <objc/runtime.h>
#include <math.h>

@interface NSLayoutConstraint (NSAutoLayoutEngine)
- (NSString *) _symbolicConstant;
@end

@interface NSView (NSAutoLayoutEngine)
- (NSLayoutPriority) contentHuggingPriorityForOrientation: (NSLayoutConstraintOrientation) orientation;
- (NSLayoutPriority) contentCompressionResistancePriorityForOrientation:
        (NSLayoutConstraintOrientation) orientation;
@end

@interface _NSAutoLayoutWindowState : NSObject {
@public
    BOOL needsLayout;
    BOOL inLayout;
    NSSize lastSize;
}
@end

@implementation _NSAutoLayoutWindowState
@end

static char NSAutoLayoutWindowStateKey;
static char NSAutoLayoutUpdatedKey;

static _NSAutoLayoutWindowState *stateForWindow(NSWindow *window) {
    _NSAutoLayoutWindowState *state =
            objc_getAssociatedObject(window, &NSAutoLayoutWindowStateKey);
    if (state == nil) {
        state = [[_NSAutoLayoutWindowState new] autorelease];
        state->needsLayout = YES;
        objc_setAssociatedObject(window, &NSAutoLayoutWindowStateKey, state,
                                 OBJC_ASSOCIATION_RETAIN);
    }
    return state;
}

void NSAutoLayoutSetNeedsLayout(NSWindow *window) {
    if (window == nil)
        return;
    _NSAutoLayoutWindowState *state = stateForWindow(window);
    if (!state->inLayout)
        state->needsLayout = YES;
}

// --- El sistema ---------------------------------------------------------------

typedef struct {
    NSView *view;
    int parent;   // índice de la madre, -1 en la raíz
    NSRect abs;   // y hacia abajo desde la raíz
    int x, y, w, h;
    BOOL participates;
} LayoutNode;

typedef struct {
    LayoutSolver *solver;
    LayoutNode *nodes;
    int count;
    CFMutableDictionaryRef index; // NSView * → índice + 1
    int brokenCount;
} LayoutSystem;

static int nodeIndex(LayoutSystem *sys, id item) {
    if (item == nil)
        return -1;
    intptr_t i = (intptr_t) CFDictionaryGetValue(sys->index, item);
    return (int) i - 1;
}

// Recorre el árbol en preorden con la posición absoluta de cada vista.
static void collect(LayoutSystem *sys, NSView *view, int parent, NSMutableArray *constraints,
                    int *capacity) {
    if (sys->count == *capacity) {
        *capacity *= 2;
        sys->nodes = realloc(sys->nodes, sizeof(LayoutNode) * *capacity);
    }
    int i = sys->count++;
    LayoutNode *node = &sys->nodes[i];
    memset(node, 0, sizeof(*node));
    node->view = view;
    node->parent = parent;
    NSRect frame = [view frame];
    if (parent < 0) {
        node->abs = NSMakeRect(0, 0, frame.size.width, frame.size.height);
    } else {
        NSView *superview = sys->nodes[parent].view;
        NSRect base = sys->nodes[parent].abs, bounds = [superview bounds];
        node->abs.origin.x = base.origin.x + frame.origin.x - bounds.origin.x;
        if ([superview isFlipped])
            node->abs.origin.y = base.origin.y + frame.origin.y - bounds.origin.y;
        else
            node->abs.origin.y = base.origin.y + bounds.size.height -
                                 (NSMaxY(frame) - bounds.origin.y);
        node->abs.size = frame.size;
    }
    CFDictionarySetValue(sys->index, view, (const void *) (intptr_t) (i + 1));
    [constraints addObjectsFromArray: [view constraints]];
    for (NSView *subview in [view subviews])
        collect(sys, subview, i, constraints, capacity);
}

static void addConstraint(LayoutSystem *sys, int count, int *vars, double *coefs, double constant,
                          int relation, double priority, NSLayoutConstraint *source) {
    if (LayoutSolverAddConstraint(sys->solver, vars, coefs, count, constant, relation, priority))
        return;
    // Obligatoria en conflicto: se rompe, como en AppKit.
    LayoutSolverAddConstraint(sys->solver, vars, coefs, count, constant, relation, 999);
    if (sys->brokenCount++ == 0 && source != nil)
        NSLog(@"Auto Layout: no se pueden cumplir todas las restricciones; se rompe %@ (%@ %ld, %@ %ld, %g)",
              source, [[source firstItem] class], (long) [source firstAttribute],
              [[source secondItem] class], (long) [source secondAttribute], [source constant]);
}

// v - madre.v = valor, con el peso dado.
static void relative(LayoutSystem *sys, int var, int parentVar, double value, double priority) {
    int vars[2] = {var, parentVar};
    double coefs[2] = {1, -1};
    addConstraint(sys, parentVar < 0 ? 1 : 2, vars, coefs, -value, LayoutRelationEqual, priority, nil);
}

static void fixToSuperview(LayoutSystem *sys, LayoutNode *node, LayoutNode *parent, BOOL flipped) {
    NSAutoresizingMaskOptions mask = [node->view autoresizingMask];
    NSRect a = node->abs, p = parent->abs;

    // Horizontal: margen izquierdo, ancho y margen derecho; quedan fijos los
    // que no son flexibles (si son los tres, el derecho sobra).
    BOOL left = !(mask & NSViewMinXMargin), width = !(mask & NSViewWidthSizable),
         right = !(mask & NSViewMaxXMargin);
    if (left && width && right)
        right = NO;
    if (left)
        relative(sys, node->x, parent->x, a.origin.x - p.origin.x, LayoutPriorityRequired);
    if (width)
        relative(sys, node->w, -1, a.size.width, LayoutPriorityRequired);
    if (right) {
        int vars[4] = {parent->x, parent->w, node->x, node->w};
        double coefs[4] = {1, 1, -1, -1};
        addConstraint(sys, 4, vars, coefs, -(NSMaxX(p) - NSMaxX(a)), LayoutRelationEqual,
                      LayoutPriorityRequired, nil);
    }

    // Vertical: «MinY» es el margen de abajo si la madre no está volteada.
    BOOL minY = !(mask & NSViewMinYMargin), height = !(mask & NSViewHeightSizable),
         maxY = !(mask & NSViewMaxYMargin);
    BOOL top = flipped ? minY : maxY, bottom = flipped ? maxY : minY;
    if (top && height && bottom)
        bottom = NO;
    if (top)
        relative(sys, node->y, parent->y, a.origin.y - p.origin.y, LayoutPriorityRequired);
    if (height)
        relative(sys, node->h, -1, a.size.height, LayoutPriorityRequired);
    if (bottom) {
        int vars[4] = {parent->y, parent->h, node->y, node->h};
        double coefs[4] = {1, 1, -1, -1};
        addConstraint(sys, 4, vars, coefs, -(NSMaxY(p) - NSMaxY(a)), LayoutRelationEqual,
                      LayoutPriorityRequired, nil);
    }
}

static void addIntrinsicSize(LayoutSystem *sys, LayoutNode *node) {
    NSSize size = [node->view intrinsicContentSize];
    struct {
        CGFloat value;
        int var;
        NSLayoutConstraintOrientation orientation;
    } axes[2] = {
        {size.width, node->w, NSLayoutConstraintOrientationHorizontal},
        {size.height, node->h, NSLayoutConstraintOrientationVertical},
    };
    for (int k = 0; k < 2; k++) {
        if (axes[k].value == NSViewNoIntrinsicMetric || axes[k].value < 0)
            continue;
        double hugging = [node->view contentHuggingPriorityForOrientation: axes[k].orientation];
        double resistance = [node->view
                contentCompressionResistancePriorityForOrientation: axes[k].orientation];
        int var = axes[k].var;
        double one = 1;
        if (hugging > 0)
            addConstraint(sys, 1, &var, &one, -axes[k].value, LayoutRelationLessOrEqual, hugging, nil);
        if (resistance > 0)
            addConstraint(sys, 1, &var, &one, -axes[k].value, LayoutRelationGreaterOrEqual,
                          resistance, nil);
    }
}

// El atributo como términos lineales sobre las variables de la vista.
// Devuelve cuántos términos puso, o 0 si el atributo no se maneja.
static int attributeTerms(LayoutNode *node, NSLayoutAttribute attribute, double factor, int *vars,
                          double *coefs) {
    switch (attribute) {
    case NSLayoutAttributeLeft:
    case NSLayoutAttributeLeading:
        vars[0] = node->x, coefs[0] = factor;
        return 1;
    case NSLayoutAttributeRight:
    case NSLayoutAttributeTrailing:
        vars[0] = node->x, coefs[0] = factor;
        vars[1] = node->w, coefs[1] = factor;
        return 2;
    case NSLayoutAttributeTop:
    case NSLayoutAttributeFirstBaseline: // aproximada: el borde de arriba
        vars[0] = node->y, coefs[0] = factor;
        return 1;
    case NSLayoutAttributeBottom:
    case NSLayoutAttributeLastBaseline: // aproximada: el borde de abajo
        vars[0] = node->y, coefs[0] = factor;
        vars[1] = node->h, coefs[1] = factor;
        return 2;
    case NSLayoutAttributeWidth:
        vars[0] = node->w, coefs[0] = factor;
        return 1;
    case NSLayoutAttributeHeight:
        vars[0] = node->h, coefs[0] = factor;
        return 1;
    case NSLayoutAttributeCenterX:
        vars[0] = node->x, coefs[0] = factor;
        vars[1] = node->w, coefs[1] = factor / 2;
        return 2;
    case NSLayoutAttributeCenterY:
        vars[0] = node->y, coefs[0] = factor;
        vars[1] = node->h, coefs[1] = factor / 2;
        return 2;
    default:
        return 0;
    }
}

static void addLayoutConstraint(LayoutSystem *sys, NSLayoutConstraint *c) {
    int first = nodeIndex(sys, [c firstItem]);
    int second = nodeIndex(sys, [c secondItem]);
    if (first < 0 || ([c secondItem] != nil && second < 0))
        return; // guías de layout u otra ventana: todavía no

    int vars[4];
    double coefs[4];
    int n = attributeTerms(&sys->nodes[first], [c firstAttribute], 1, vars, coefs);
    if (n == 0)
        return;
    if (second >= 0 && [c secondAttribute] != NSLayoutAttributeNotAnAttribute) {
        int m = attributeTerms(&sys->nodes[second], [c secondAttribute], -[c multiplier],
                               vars + n, coefs + n);
        if (m == 0)
            return;
        n += m;
    }

    double constant = [c constant];
    if ([[c _symbolicConstant] isEqualToString: @"NSSpace"]) {
        // El espacio estándar de Interface Builder: 20 hasta el borde de la
        // madre, 8 entre hermanas.
        NSView *a = [c firstItem], *b = [c secondItem];
        BOOL edge = [a superview] == b || [b superview] == a;
        constant = (constant < 0 ? -1 : 1) * (edge ? 20 : 8);
    }
    addConstraint(sys, n, vars, coefs, -constant, (int) [c relation], [c priority], c);
}

static NSRect roundedAbs(LayoutSystem *sys, LayoutNode *node) {
    double x = LayoutSolverValue(sys->solver, node->x);
    double y = LayoutSolverValue(sys->solver, node->y);
    double w = LayoutSolverValue(sys->solver, node->w);
    double h = LayoutSolverValue(sys->solver, node->h);
    double x0 = round(x), y0 = round(y);
    return NSMakeRect(x0, y0, MAX(0, round(x + w) - x0), MAX(0, round(y + h) - y0));
}

static void updateConstraintsIfNeeded(NSView *view) {
    for (NSView *subview in [view subviews])
        updateConstraintsIfNeeded(subview);
    if (objc_getAssociatedObject(view, &NSAutoLayoutUpdatedKey) == nil ||
        [view needsUpdateConstraints]) {
        objc_setAssociatedObject(view, &NSAutoLayoutUpdatedKey, (id) kCFBooleanTrue,
                                 OBJC_ASSOCIATION_ASSIGN);
        [view updateConstraints];
        [view setNeedsUpdateConstraints: NO];
    }
}

static void callLayout(NSView *view) {
    [view layout];
    for (NSView *subview in [[[view subviews] copy] autorelease])
        callLayout(subview);
}

static BOOL solveAndApply(NSView *root) {
    NSMutableArray *constraints = [NSMutableArray array];
    LayoutSystem sys = {0};
    int capacity = 64;
    sys.nodes = malloc(sizeof(LayoutNode) * capacity);
    sys.index = CFDictionaryCreateMutable(NULL, 0, NULL, NULL);
    collect(&sys, root, -1, constraints, &capacity);

    BOOL applied = NO;
    if ([constraints count] > 0) {
        // Participan las vistas que nombra una restricción y sus antepasados.
        for (NSLayoutConstraint *c in constraints) {
            id items[2] = {[c firstItem], [c secondItem]};
            for (int k = 0; k < 2; k++)
                for (int i = nodeIndex(&sys, items[k]); i >= 0 && !sys.nodes[i].participates;
                     i = sys.nodes[i].parent)
                    sys.nodes[i].participates = YES;
        }
        sys.nodes[0].participates = YES;

        sys.solver = LayoutSolverCreate();
        for (int i = 0; i < sys.count; i++) {
            LayoutNode *node = &sys.nodes[i];
            if (!node->participates)
                continue;
            node->x = LayoutSolverNewVariable(sys.solver);
            node->y = LayoutSolverNewVariable(sys.solver);
            node->w = LayoutSolverNewVariable(sys.solver);
            node->h = LayoutSolverNewVariable(sys.solver);
        }

        LayoutNode *rootNode = &sys.nodes[0];
        relative(&sys, rootNode->x, -1, 0, LayoutPriorityRequired);
        relative(&sys, rootNode->y, -1, 0, LayoutPriorityRequired);
        relative(&sys, rootNode->w, -1, rootNode->abs.size.width, LayoutPriorityRequired);
        relative(&sys, rootNode->h, -1, rootNode->abs.size.height, LayoutPriorityRequired);

        for (int i = 1; i < sys.count; i++) {
            LayoutNode *node = &sys.nodes[i];
            if (!node->participates)
                continue;
            LayoutNode *parent = &sys.nodes[node->parent];
            if ([node->view translatesAutoresizingMaskIntoConstraints])
                fixToSuperview(&sys, node, parent, [parent->view isFlipped]);
            else
                addIntrinsicSize(&sys, node);
            relative(&sys, node->x, parent->x, node->abs.origin.x - parent->abs.origin.x, 0.5);
            relative(&sys, node->y, parent->y, node->abs.origin.y - parent->abs.origin.y, 0.5);
            relative(&sys, node->w, -1, node->abs.size.width, 0.5);
            relative(&sys, node->h, -1, node->abs.size.height, 0.5);
        }

        for (NSLayoutConstraint *c in constraints)
            addLayoutConstraint(&sys, c);

        // Los frames, de la raíz hacia abajo: cada madre ya tiene el suyo.
        NSRect *solved = malloc(sizeof(NSRect) * sys.count);
        for (int i = 0; i < sys.count; i++) {
            LayoutNode *node = &sys.nodes[i];
            if (!node->participates)
                continue;
            solved[i] = roundedAbs(&sys, node);
            if (i == 0)
                continue;
            NSView *superview = sys.nodes[node->parent].view;
            NSRect p = solved[node->parent], a = solved[i];
            NSRect bounds = [superview bounds];
            NSRect frame;
            frame.size = a.size;
            frame.origin.x = bounds.origin.x + a.origin.x - p.origin.x;
            if ([superview isFlipped])
                frame.origin.y = bounds.origin.y + a.origin.y - p.origin.y;
            else
                frame.origin.y = bounds.origin.y + bounds.size.height -
                                 (a.origin.y - p.origin.y) - a.size.height;
            if (!NSEqualRects(frame, [node->view frame])) {
                [node->view setFrame: frame];
                applied = YES;
            }
        }
        free(solved);
        LayoutSolverDestroy(sys.solver);
    }
    CFRelease(sys.index);
    free(sys.nodes);
    return applied;
}

void NSAutoLayoutLayoutIfNeeded(NSWindow *window, NSView *root) {
    if (window == nil || root == nil)
        return;
    _NSAutoLayoutWindowState *state = stateForWindow(window);
    NSSize size = [root frame].size;
    if (state->inLayout || (!state->needsLayout && NSEqualSizes(size, state->lastSize)))
        return;

    state->inLayout = YES;
    @autoreleasepool {
        updateConstraintsIfNeeded(root);
        if (solveAndApply(root))
            [root setNeedsDisplay: YES];
        callLayout(root);
    }
    state->inLayout = NO;
    state->needsLayout = NO;
    state->lastSize = [root frame].size;
}
