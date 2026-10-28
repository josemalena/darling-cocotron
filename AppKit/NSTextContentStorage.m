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

#import <AppKit/NSTextContentStorage.h>
#import <Foundation/NSInvocation.h>
#import <Foundation/NSMethodSignature.h>
#import <Foundation/NSString.h>
#import <Foundation/NSObjCRuntime.h>

// A diferencia de los stubs de siempre (firma «v@:»), un mensaje desconocido
// se responde con firma de objeto y retorno en cero: quien espera un objeto
// recibe nil y no basura del registro de retorno (así cayó la Touch Bar).
#define NIL_RETURNING_STUB                                                      \
    -(NSMethodSignature *) methodSignatureForSelector: (SEL) selector {         \
        NSMethodSignature *signature = [super methodSignatureForSelector: selector]; \
        return signature != nil ? signature                                     \
                                : [NSMethodSignature signatureWithObjCTypes: "@@:"]; \
    }                                                                           \
    -(void) forwardInvocation: (NSInvocation *) invocation {                    \
        id nothing = nil;                                                       \
        NSLog(@"Stub called: %@ in %@", NSStringFromSelector([invocation selector]), [self class]); \
        [invocation setReturnValue: &nothing];                                  \
    }

@implementation NSTextContentStorage
NIL_RETURNING_STUB
@end

@implementation NSTextLayoutManager
NIL_RETURNING_STUB
@end
