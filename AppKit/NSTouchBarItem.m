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

#import <AppKit/NSTouchBarItem.h>
#import <objc/runtime.h>

NSTouchBarItemIdentifier const NSTouchBarItemIdentifierFixedSpaceLarge =
        @"NSTouchBarItemIdentifierFixedSpaceLarge";
NSTouchBarItemIdentifier const NSTouchBarItemIdentifierFixedSpaceSmall =
        @"NSTouchBarItemIdentifierFixedSpaceSmall";
NSTouchBarItemIdentifier const NSTouchBarItemIdentifierFlexibleSpace =
        @"NSTouchBarItemIdentifierFlexibleSpace";
NSTouchBarItemIdentifier const NSTouchBarItemIdentifierOtherItemsProxy =
        @"NSTouchBarItemIdentifierOtherItemsProxy";
NSTouchBarItemIdentifier const NSTouchBarItemIdentifierCharacterPicker =
        @"NSTouchBarItemIdentifierCharacterPicker";

@interface NSColorPickerTouchBarItem : NSTouchBarItem
@end

@interface NSSharingServicePickerTouchBarItem : NSTouchBarItem
@end

@interface NSSliderTouchBarItem : NSTouchBarItem
@end

@implementation NSTouchBarItem

static char NSTouchBarItemIdentifierKey, NSTouchBarItemLabelKey, NSTouchBarItemPriorityKey;

- (instancetype)initWithIdentifier:(NSTouchBarItemIdentifier)identifier
{
    self = [super init];
    if (self != nil)
        objc_setAssociatedObject(self, &NSTouchBarItemIdentifierKey, identifier, OBJC_ASSOCIATION_COPY_NONATOMIC);
    return self;
}

- (NSTouchBarItemIdentifier)identifier
{
    return objc_getAssociatedObject(self, &NSTouchBarItemIdentifierKey);
}

- (NSString *)customizationLabel
{
    return objc_getAssociatedObject(self, &NSTouchBarItemLabelKey) ?: @"";
}

- (void)setCustomizationLabel:(NSString *)label
{
    objc_setAssociatedObject(self, &NSTouchBarItemLabelKey, label, OBJC_ASSOCIATION_COPY_NONATOMIC);
}

- (float)visibilityPriority
{
    return [objc_getAssociatedObject(self, &NSTouchBarItemPriorityKey) floatValue];
}

- (void)setVisibilityPriority:(float)priority
{
    objc_setAssociatedObject(self, &NSTouchBarItemPriorityKey, [NSNumber numberWithFloat:priority], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

- (BOOL)isVisible
{
    return NO;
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

@implementation NSColorPickerTouchBarItem

- (NSMethodSignature *)methodSignatureForSelector:(SEL)aSelector
{
    return [NSMethodSignature signatureWithObjCTypes: "v@:"];
}

- (void)forwardInvocation:(NSInvocation *)anInvocation
{
    NSLog(@"Stub called: %@ in %@", NSStringFromSelector([anInvocation selector]), [self class]);
}

@end

@implementation NSSharingServicePickerTouchBarItem

- (NSMethodSignature *)methodSignatureForSelector:(SEL)aSelector
{
    return [NSMethodSignature signatureWithObjCTypes: "v@:"];
}

- (void)forwardInvocation:(NSInvocation *)anInvocation
{
    NSLog(@"Stub called: %@ in %@", NSStringFromSelector([anInvocation selector]), [self class]);
}

@end

@implementation NSSliderTouchBarItem

- (NSMethodSignature *)methodSignatureForSelector:(SEL)aSelector
{
    return [NSMethodSignature signatureWithObjCTypes: "v@:"];
}

- (void)forwardInvocation:(NSInvocation *)anInvocation
{
    NSLog(@"Stub called: %@ in %@", NSStringFromSelector([anInvocation selector]), [self class]);
}

@end
