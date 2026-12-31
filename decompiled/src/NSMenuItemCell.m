// SPDX-License-Identifier: MIT
/* NSMenuItemCell.m — from pears (upstream/pears/AppKit/src/NSMenuItemCell.m, MIT).
 * Modified for pearOS, after test/stack_probe.m against Apple's AppKit: needsDisplay starts off, the tag is the item's
 * tag, state image width 18, the key equivalent is not copied into the cell, cell width = title + 41 (+ image + 6),
 * 21 high (at scale 1), a separator is 8 x 12.  pears' subtitle and on/off state images are left out (our NSMenuItem has neither).
 * Not measured: the width of a key equivalent (Apple answers 0 for a cell outside a menu), drawing. */
#import "NSMenuItemCell.h"
#import "NSMenuItem.h"
#import "NSImage.h"
#import "NSColor.h"
#import "NSFont.h"
extern NSString *const NSFontAttributeName;
extern NSString *const NSForegroundColorAttributeName;
@interface NSColor (OpenMenuItemCellColors)
+ (NSColor *)controlTextColor;
+ (NSColor *)disabledControlTextColor;
@end
@interface NSImage (OpenMenuItemCellImage)
- (void)drawInRect:(CGRect)rect;
@end
@interface NSString (OpenMenuItemCellDrawing)
- (CGSize)sizeWithAttributes:(NSDictionary *)attributes;
- (void)drawAtPoint:(CGPoint)point withAttributes:(NSDictionary *)attributes;
@end

@implementation NSMenuItemCell {
    NSMenuItem *_item;
    BOOL _sized, _dirty;
}
- (NSMenuItem *)menuItem { return _item; }
- (void)setMenuItem:(NSMenuItem *)item
{
    _item = item;
    [self setTitle:[item title] ?: @""];
    [self setState:[item state]];
    _sized = NO;
}
- (NSString *)title { return [_item title] ?: @""; }
- (NSImage *)image { return [_item image]; }
- (BOOL)needsSizing { return !_sized; }
- (void)setNeedsSizing:(BOOL)flag { _sized = !flag; }
- (BOOL)needsDisplay { return _dirty; }
- (void)setNeedsDisplay:(BOOL)flag { _dirty = flag; }
- (NSInteger)tag { return [_item tag]; }
- (void)setTag:(NSInteger)tag { [_item setTag:tag]; }
- (NSString *)keyEquivalent { return @""; }
- (CGFloat)titleWidth
{
    NSString *t = [self title];
    return [t length] ? [t sizeWithAttributes:@{ NSFontAttributeName: [NSFont systemFontOfSize:13] }].width + 4 : 0;	/* Apple's is 4 more than the text */
}
- (CGFloat)imageWidth { return [_item image] ? [[_item image] size].width : 0; }
- (CGFloat)stateImageWidth { return [_item isSeparatorItem] ? 0 : 18; }
- (CGFloat)keyEquivalentWidth { return 0; }
- (void)calcSize { _sized = YES; }
- (CGSize)cellSize
{
    if ([_item isSeparatorItem]) return CGSizeMake(8, 12);
    CGFloat w = [self titleWidth] + 41, i = [self imageWidth];
    return CGSizeMake(i > 0 ? w + i + 6 : w, 21);
}
- (void)drawWithFrame:(CGRect)frame inView:(id)view
{
    _dirty = NO;
    if ([_item isSeparatorItem]) {
        [[NSColor grayColor] set];
        NSRectFill(CGRectMake(frame.origin.x + 6, frame.origin.y + frame.size.height / 2, MAX(0, frame.size.width - 12), 1));
        return;
    }
    NSDictionary *a = @{ NSFontAttributeName: [NSFont systemFontOfSize:13],
                         NSForegroundColorAttributeName: [_item isEnabled] ? [NSColor controlTextColor] : [NSColor disabledControlTextColor] };
    CGFloat x = frame.origin.x + [self stateImageWidth] + 8, y = frame.origin.y + frame.size.height / 2 - 8;
    if ([_item state]) [@"✓" drawAtPoint:CGPointMake(frame.origin.x + 5, y) withAttributes:a];
    if ([_item image]) {
        CGSize s = [[_item image] size];
        [[_item image] drawInRect:CGRectMake(x, frame.origin.y + (frame.size.height - s.height) / 2, s.width, s.height)];
        x += s.width + 6;
    }
    [[self title] drawAtPoint:CGPointMake(x, y) withAttributes:a];
}
@end
