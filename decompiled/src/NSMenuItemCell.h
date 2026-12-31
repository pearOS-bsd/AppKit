// SPDX-License-Identifier: MIT
/* NSMenuItemCell.h — from pears (upstream/pears, MIT). Modified for pearOS: no ivars in the header. */
#import "NSButtonCell.h"
@class NSMenuItem;

@interface NSMenuItemCell : NSButtonCell
@property (nonatomic, strong) NSMenuItem *menuItem;
@property (nonatomic) BOOL needsSizing;
@property (nonatomic) BOOL needsDisplay;
@property (nonatomic, readonly) CGFloat stateImageWidth;
@property (nonatomic, readonly) CGFloat imageWidth;
@property (nonatomic, readonly) CGFloat titleWidth;
@property (nonatomic, readonly) CGFloat keyEquivalentWidth;
- (void)calcSize;
- (CGSize)cellSize;
- (void)drawWithFrame:(CGRect)frame inView:(id)view;
@end
