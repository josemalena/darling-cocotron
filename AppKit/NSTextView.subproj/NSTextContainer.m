/* Copyright (c) 2006-2007 Christopher J. W. Lloyd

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

#import <AppKit/NSLayoutManager.h>
#import <AppKit/NSRaise.h>
#import <AppKit/NSTextContainer.h>
#import <AppKit/NSTextStorage.h>
#import <AppKit/NSTextView.h>
#import <Foundation/NSKeyedArchiver.h>

@implementation NSTextContainer

- initWithCoder: (NSCoder *) coder {
    if ([coder allowsKeyedCoding]) {
        NSKeyedUnarchiver *keyed = (NSKeyedUnarchiver *) coder;

        _size.width = [keyed decodeFloatForKey: @"NSWidth"];
        _size.height = 1e7;
        _textView = [keyed decodeObjectForKey: @"NSTextView"];
        _layoutManager = [keyed decodeObjectForKey: @"NSLayoutManager"];
        _lineFragmentPadding = 0;

        int flags = [coder decodeIntForKey: @"NSTCFlags"];
        _widthTracksTextView = (flags & 1) != 0;
        _heightTracksTextView = (flags & 2) != 0;
        // TODO: maximumNumberOfLines
    } else {
        [NSException raise: NSInvalidArgumentException
                    format: @"-[%@ %s] is not implemented for coder %@",
                            [self class], sel_getName(_cmd), coder];
    }
    return self;
}

- initWithContainerSize: (NSSize) size {
    _size = size;
    _textView = nil;
    _layoutManager = nil;
    _lineFragmentPadding = 0;
    _maximumNumberOfLines = 0;
    _widthTracksTextView = YES;
    _heightTracksTextView = YES;
    return self;
}

- (void) dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver: self];
    // Primero se suelta el puntero: el view, al morir, llama setTextView: nil
    // en este mismo container y no debe soltarse dos veces.
    NSTextView *textView = _textView;
    BOOL retained = _retainsTextView;
    _textView = nil;
    _retainsTextView = NO;
    if (retained)
        [textView release];
    [super dealloc];
}

// Fork: para un view que creó la red él mismo (initWithFrame:) y retiene el
// storage: si el container también lo retuviera, nadie se liberaría nunca.
- (void) _releaseTextViewOwnership {
    if (_retainsTextView) {
        _retainsTextView = NO;
        [_textView release];
    }
}
- (NSSize) containerSize {
    return _size;
}

- (NSTextView *) textView {
    return _textView;
}

- (BOOL) widthTracksTextView {
    return _widthTracksTextView;
}

- (BOOL) heightTracksTextView {
    return _heightTracksTextView;
}

- (NSLayoutManager *) layoutManager {
    return _layoutManager;
}

- (CGFloat) lineFragmentPadding {
    return _lineFragmentPadding;
}

- (NSUInteger) maximumNumberOfLines {
    return _maximumNumberOfLines;
}

// Como en macOS: la orientación es la de la vista de texto, y horizontal si
// no tiene. TextEdit la consulta al guardar; sin este método, el Save lanzaba
// una excepción y no escribía nada.
- (NSTextLayoutOrientation) layoutOrientation {
    if (_textView != nil)
        return [_textView layoutOrientation];
    return NSTextLayoutOrientationHorizontal;
}

- (void) setContainerSize: (NSSize) size {
    if (!NSEqualSizes(_size, size)) {
        _size = size;
        [_layoutManager textContainerChangedGeometry: self];
    }
}

- (void) setTextView: (NSTextView *) textView {
    if (_heightTracksTextView || _widthTracksTextView) {
        if (_textView) {
            [[NSNotificationCenter defaultCenter]
                    removeObserver: self
                              name: NSViewFrameDidChangeNotification
                            object: _textView];
        }
    }
    // Fork: el container retiene a su view (ver _retainsTextView).
    NSTextView *previous = _textView;
    BOOL previousRetained = _retainsTextView;
    if (textView != previous) {
        _textView = [textView retain];
        _retainsTextView = (textView != nil);
        if (previousRetained)
            [previous release];
    }
    [_textView setTextContainer: self];
    if (_heightTracksTextView || _widthTracksTextView) {
        if (_textView) {
            [_textView setPostsFrameChangedNotifications: YES];
            [[NSNotificationCenter defaultCenter]
                    addObserver: self
                       selector: @selector(_textViewFrameDidChange:)
                           name: NSViewFrameDidChangeNotification
                         object: _textView];
        }
    }
}

- (void) _textViewFrameDidChange: (NSNotification *) notification {
    if ([notification object] == _textView) {
        NSSize newSize = _size;
        NSSize textViewSize = [_textView frame].size;
        if (_widthTracksTextView) {
            newSize.width = textViewSize.width;
        }
        if (_heightTracksTextView) {
            newSize.height = textViewSize.height;
        }
        [self setContainerSize: newSize];
    }
}

- (void) setWidthTracksTextView: (BOOL) flag {
    if (flag != _widthTracksTextView) {
        _widthTracksTextView = flag;
        if (_textView) {
            if (_widthTracksTextView) {
                if (_heightTracksTextView == NO) {
                    // Observe our textView frame changes
                    [_textView setPostsFrameChangedNotifications: YES];
                    [[NSNotificationCenter defaultCenter]
                            addObserver: self
                               selector: @selector(_textViewFrameDidChange:)
                                   name: NSViewFrameDidChangeNotification
                                 object: _textView];
                }
            } else {
                if (_heightTracksTextView == NO) {
                    [[NSNotificationCenter defaultCenter]
                            removeObserver: self
                                      name: NSViewFrameDidChangeNotification
                                    object: _textView];
                }
            }
        }
    }
}

- (void) setHeightTracksTextView: (BOOL) flag {
    if (flag != _heightTracksTextView) {
        _heightTracksTextView = flag;
        if (_textView) {
            if (_heightTracksTextView) {
                if (_widthTracksTextView == NO) {
                    // Observe our textView frame changes
                    [_textView setPostsFrameChangedNotifications: YES];
                    [[NSNotificationCenter defaultCenter]
                            addObserver: self
                               selector: @selector(_textViewFrameDidChange:)
                                   name: NSViewFrameDidChangeNotification
                                 object: _textView];
                }
            } else {
                if (_widthTracksTextView == NO) {
                    [[NSNotificationCenter defaultCenter]
                            removeObserver: self
                                      name: NSViewFrameDidChangeNotification
                                    object: _textView];
                }
            }
        }
    }
}

- (void) setLayoutManager: (NSLayoutManager *) layoutManager {
    _layoutManager = layoutManager;
    [_textView _setTextStorage: [_layoutManager textStorage]];
}

- (void) replaceLayoutManager: (NSLayoutManager *) layoutManager {
    if (layoutManager != _layoutManager) {
        NSLayoutManager *currentLayoutManager = _layoutManager;
        NSArray *textContainers = [currentLayoutManager textContainers];

        // Move ourself from the old layout manager to the new one
        int count = [textContainers count];
        for (int i = 0; i < count; ++i) {
            NSTextContainer *container = [textContainers objectAtIndex: i];
            if (container == self) {
                [layoutManager addTextContainer: container];
                [currentLayoutManager removeTextContainerAtIndex: i];
                break;
            }
        }

        // Update our textStorage to use the new layout manager instead of the
        // old one
        NSTextStorage *textStorage = [currentLayoutManager textStorage];
        [textStorage addLayoutManager: layoutManager];
        [textStorage removeLayoutManager: currentLayoutManager];
    }
}

- (void) setLineFragmentPadding: (CGFloat) padding {
    _lineFragmentPadding = padding;
}

- (void) setMaximumNumberOfLines: (NSUInteger) maximumNumberOfLines {
    _maximumNumberOfLines = maximumNumberOfLines;
}

- (BOOL) isSimpleRectangularTextContainer {
    return YES;
}

- (BOOL) containsPoint: (NSPoint) point {
    return NSPointInRect(point, NSMakeRect(0, 0, _size.width, _size.height));
}

- (NSRect) lineFragmentRectForProposedRect: (NSRect) proposed
                            sweepDirection: (NSLineSweepDirection) sweep
                         movementDirection: (NSLineMovementDirection) movement
                             remainingRect: (NSRectPointer) remaining
{
    NSRect r = {.origin = NSZeroPoint, .size = _size};
    NSRect result = proposed;

    // We don't want to render outside of our rect
    r.origin.x += _lineFragmentPadding;
    r.size.width -= _lineFragmentPadding;
    result = NSIntersectionRect(r, result);

    if (sweep != NSLineSweepRight || movement != NSLineMovesDown)
        NSUnimplementedMethod();

    if (result.origin.x + result.size.width > _size.width)
        result.size.width = _size.width - result.origin.x;

    if (result.size.width <= 0)
        result = NSZeroRect;

    if (result.size.height <= 0)
        result = NSZeroRect;

    *remaining = NSZeroRect;

    return result;
}

@end
