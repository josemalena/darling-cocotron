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

#import <AppKit/NSLayoutConstraint.h>

// Fork: era 0xbff0000000000000, el patrón de bits de -1.0 escrito como
// entero, que C convertía a un número enorme. La clase NSLayoutConstraint
// está en Foundation.
const CGFloat NSViewNoInstrinsicMetric = -1;
const CGFloat NSViewNoIntrinsicMetric = -1;
