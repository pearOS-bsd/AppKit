// SPDX-License-Identifier: MIT
#pragma once

#import <AppKit/NSButtonCell.h>

@class NSMenuItem;

@interface NSMenuItemCell : NSButtonCell {
@private
    NSMenuItem *_item;
    id _keUniquer;
    struct {
        unsigned int needsSizing:1;
        unsigned int reserved:1;
        unsigned int needsDisplay:1;
    } _micFlags;
}
@property (nonatomic, retain) NSMenuItem *menuItem;
@property (nonatomic) signed char needsSizing;
@property (nonatomic) signed char needsDisplay;
@property (nonatomic, readonly) double stateImageWidth;
@property (nonatomic, readonly) double imageWidth;
@property (nonatomic, readonly) double titleWidth;
@property (nonatomic, readonly) double keyEquivalentWidth;
@property (nonatomic) long long tag;
- (void)calcSize;
- (NSSize)cellSize;
- (void)drawWithFrame:(NSRect)frame inView:(id)view;
@end
