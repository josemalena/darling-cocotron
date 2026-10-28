/*
 This file is part of Darling.

 Copyright (C) 2019 Lubos Dolezel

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

#import <AppKit/NSTouchBar.h>
#import <AppKit/NSView.h>
#import <objc/runtime.h>

// i'm assuming this inherits from NSView (TODO: check this assumption)
@interface NSTouchBarView : NSView
@end

// again, i'm assuming this inherits from NSTouchBarView and this should be checked later
@interface NSTouchBarItemContainerView : NSTouchBarView
@end

@implementation NSTouchBar

static char NSTouchBarStateKey, NSTouchBarDelegateKey;

- (NSMutableDictionary *)_touchBarState
{
    NSMutableDictionary *state = objc_getAssociatedObject(self, &NSTouchBarStateKey);
    if (state == nil) {
        state = [NSMutableDictionary dictionary];
        objc_setAssociatedObject(self, &NSTouchBarStateKey, state, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    return state;
}

- (id<NSTouchBarDelegate>)delegate
{
    return objc_getAssociatedObject(self, &NSTouchBarDelegateKey);
}

- (void)setDelegate:(id<NSTouchBarDelegate>)delegate
{
    objc_setAssociatedObject(self, &NSTouchBarDelegateKey, delegate, OBJC_ASSOCIATION_ASSIGN);
}

#define TOUCHBAR_COPY_PROPERTY(type, getter, setter, fallback) \
- (type)getter { return [[self _touchBarState] objectForKey:@#getter] ?: (fallback); } \
- (void)setter:(type)value { \
    id copy = [value copy]; \
    if (copy != nil) [[self _touchBarState] setObject:copy forKey:@#getter]; \
    else [[self _touchBarState] removeObjectForKey:@#getter]; \
    [copy release]; \
}

TOUCHBAR_COPY_PROPERTY(NSArray *, defaultItemIdentifiers, setDefaultItemIdentifiers, [NSArray array])
TOUCHBAR_COPY_PROPERTY(NSArray *, customizationAllowedItemIdentifiers, setCustomizationAllowedItemIdentifiers, [NSArray array])
TOUCHBAR_COPY_PROPERTY(NSArray *, customizationRequiredItemIdentifiers, setCustomizationRequiredItemIdentifiers, [NSArray array])
TOUCHBAR_COPY_PROPERTY(NSString *, customizationIdentifier, setCustomizationIdentifier, nil)
TOUCHBAR_COPY_PROPERTY(NSString *, principalItemIdentifier, setPrincipalItemIdentifier, nil)
#undef TOUCHBAR_COPY_PROPERTY

- (NSSet *)templateItems
{
    return [[self _touchBarState] objectForKey:@"templateItems"] ?: [NSSet set];
}

- (void)setTemplateItems:(NSSet *)items
{
    NSSet *copy = [items copy];
    if (copy != nil) [[self _touchBarState] setObject:copy forKey:@"templateItems"];
    else [[self _touchBarState] removeObjectForKey:@"templateItems"];
    [copy release];
}

- (NSArray *)itemIdentifiers
{
    return [self defaultItemIdentifiers];
}

- (BOOL)isVisible
{
    // El modelo existe, pero Linux todavía no tiene un presentador de Touch Bar.
    return NO;
}

// Compatibilidad con el nombre anterior que usan algunas apps de Catalina.
- (void)setCustomizationDefaultItemIdentifiers:(NSArray *)identifiers
{
    [self setDefaultItemIdentifiers:identifiers];
}

- (NSArray *)customizationDefaultItemIdentifiers
{
    return [self defaultItemIdentifiers];
}

- (NSTouchBarItem *)itemForIdentifier:(NSTouchBarItemIdentifier)identifier
{
    if (identifier == nil) return nil;
    NSMutableDictionary *items = [[self _touchBarState] objectForKey:@"items"];
    NSTouchBarItem *item = [items objectForKey:identifier];
    if (item != nil) return item;

    for (NSTouchBarItem *candidate in [self templateItems]) {
        if ([[candidate identifier] isEqualToString:identifier]) {
            item = candidate;
            break;
        }
    }
    id<NSTouchBarDelegate> delegate = [self delegate];
    if (item == nil && [delegate respondsToSelector:@selector(touchBar:makeItemForIdentifier:)])
        item = [delegate touchBar:self makeItemForIdentifier:identifier];
    if (item != nil) {
        if (items == nil) {
            items = [NSMutableDictionary dictionary];
            [[self _touchBarState] setObject:items forKey:@"items"];
        }
        [items setObject:item forKey:identifier];
    }
    return item;
}

- (NSMethodSignature *)methodSignatureForSelector:(SEL)aSelector
{
    NSMethodSignature *signature = [super methodSignatureForSelector:aSelector];
    if (signature != nil) return signature;
    return [NSMethodSignature signatureWithObjCTypes: "v@:"];
}

- (void)forwardInvocation:(NSInvocation *)anInvocation
{
    NSLog(@"Stub called: %@ in %@", NSStringFromSelector([anInvocation selector]), [self class]);
}

@end

@implementation NSTouchBarView

- (NSMethodSignature *)methodSignatureForSelector:(SEL)aSelector
{
    return [NSMethodSignature signatureWithObjCTypes: "v@:"];
}

- (void)forwardInvocation:(NSInvocation *)anInvocation
{
    NSLog(@"Stub called: %@ in %@", NSStringFromSelector([anInvocation selector]), [self class]);
}

@end

@implementation NSTouchBarItemContainerView

- (NSMethodSignature *)methodSignatureForSelector:(SEL)aSelector
{
    return [NSMethodSignature signatureWithObjCTypes: "v@:"];
}

- (void)forwardInvocation:(NSInvocation *)anInvocation
{
    NSLog(@"Stub called: %@ in %@", NSStringFromSelector([anInvocation selector]), [self class]);
}

@end
