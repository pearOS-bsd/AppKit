/* OpenControls.m — what the controls need to be drawn and used on wsd (look: docs/UI-MAC.md, dark): slider, pop-up, check box and radio, table (rows of the data source) */
#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
#import "NSColor.h"
#import "NSGraphicsContext.h"
#import "NSEvent.h"
#import "NSWindow.h"
#import "NSView.h"
#import <objc/runtime.h>
#import "NSSlider.h"
#import "NSTextField.h"
#import "NSPopUpButton.h"
#import "NSTableView.h"
#import "NSTableColumn.h"
#import "NSButton.h"
#import "NSProgressIndicator.h"
#import "NSFont.h"
#import "OpenBackend.h"
extern void OpenDrawSlider(CGContextRef cg, CGRect b, double f, BOOL enabled);
extern void OpenDrawProgress(CGContextRef cg, CGRect b, double f);
extern void OpenDrawPopUp(CGContextRef cg, CGRect frame, NSString *title, BOOL enabled);
extern NSInteger OpenPopupMenu(NSView *anchor, NSArray *titles, NSInteger sel);
#import "NSApplication.h"
#import "NSMatrix.h"
#import "NSButtonCell.h"
#import "NSTabView.h"
#import "NSTabViewItem.h"
extern void OpenDrawCheck(CGContextRef cg, CGRect box, BOOL radio, BOOL on);
extern void OpenDrawPushButton(CGContextRef cg, CGRect frame, NSString *title, BOOL def, BOOL enabled, BOOL down);
@interface NSObject (OpenCommit)
- (void)_openBindingCommit:(NSString *)binding;
@end
/* a point of the window in the coordinates of a view */
static CGPoint OpenViewPoint(NSView *view, CGPoint p)
{
    NSMutableArray *chain = [NSMutableArray array];
    for (NSView *v = view; v && v != [[view window] contentView]; v = [v superview]) [chain insertObject:v atIndex:0];
    CGFloat ph = [[[view window] contentView] bounds].size.height;
    BOOL pflip = [[[view window] contentView] isFlipped];
    if (pflip) p.y = ph - p.y;
    for (NSView *v in chain) {
        CGRect f = [v frame];
        p.x -= f.origin.x; p.y -= f.origin.y;
        if ([v isFlipped] != pflip) p.y = f.size.height - p.y;
        pflip = [v isFlipped];
    }
    return p;
}
@protocol OpenTableDS <NSObject>
@optional
- (NSInteger)numberOfRowsInTableView:(NSTableView *)t;
- (id)tableView:(NSTableView *)t objectValueForTableColumn:(NSTableColumn *)c row:(NSInteger)r;
@end

#define STORE(obj, key) objc_getAssociatedObject(obj, &key)
#define PUT(obj, key, val) objc_setAssociatedObject(obj, &key, val, OBJC_ASSOCIATION_RETAIN)
static CGContextRef CG(void) { return [[NSGraphicsContext currentContext] CGContext]; }
static void Text(NSString *t, CGPoint p, CGFloat size, CGFloat alpha)
{
    NSDictionary *at = @{ NSFontAttributeName: [NSFont systemFontOfSize:size], NSForegroundColorAttributeName: [NSColor colorWithCalibratedWhite:1 alpha:alpha] };
    CGSize ts = [t sizeWithAttributes:at];
    [t drawAtPoint:CGPointMake(p.x, p.y - ts.height / 2) withAttributes:at];
}
static void Round(CGContextRef cg, CGRect r, CGFloat rad) { CGPathRef p = CGPathCreateWithRoundedRect(r, rad, rad, NULL); CGContextAddPath(cg, p); CGPathRelease(p); }

/* ---- slider: 4 pt track, accent up to the knob, white knob 18 pt ---- */
static char kSV, kSMin, kSMax;
@implementation NSSlider (OpenControls)
+ (instancetype)sliderWithValue:(double)v minValue:(double)lo maxValue:(double)hi target:(id)t action:(SEL)a
{
    NSSlider *s = [[self alloc] initWithFrame:CGRectMake(0, 0, 100, 26)];
    [s setMinValue:lo]; [s setMaxValue:hi]; [s setDoubleValue:v]; [s setTarget:t]; [s setAction:a];
    return s;
}
- (double)doubleValue { return [STORE(self, kSV) doubleValue]; }
- (void)setDoubleValue:(double)v { double lo = [self minValue], hi = [self maxValue]; PUT(self, kSV, @(v < lo ? lo : v > hi ? hi : v)); [self display]; }
- (void)drawRect:(CGRect)dirty
{
    CGContextRef cg = CG(); if (!cg) return;
    double lo = [self minValue], hi = [self maxValue], f = hi > lo ? ([self doubleValue] - lo) / (hi - lo) : 0;
    OpenDrawSlider(cg, [self bounds], f, YES);
}
- (void)_openSet:(NSEvent *)e
{
    CGPoint p = [e locationInWindow]; for (NSView *v = self; v && v != [[self window] contentView]; v = [v superview]) p.x -= [v frame].origin.x;
    CGFloat w = [self bounds].size.width - 20, f = (p.x - 10) / (w > 0 ? w : 1); if (f < 0) f = 0; if (f > 1) f = 1;
    [self setDoubleValue:[self minValue] + f * ([self maxValue] - [self minValue])];
    if ([self action]) [[self target] performSelector:[self action] withObject:self];
}
- (void)mouseDown:(NSEvent *)e { [self _openSet:e]; }
- (void)mouseDragged:(NSEvent *)e { [self _openSet:e]; }
@end

/* ---- progress bar ---- */
@implementation NSProgressIndicator (OpenControls)
- (void)drawRect:(CGRect)dirty
{
    CGContextRef cg = CG(); if (!cg) return;
    double lo = [self minValue], hi = [self maxValue], f = hi > lo ? ([self doubleValue] - lo) / (hi - lo) : 0;
    OpenDrawProgress(cg, [self bounds], f);
}
@end

/* ---- delegates that nibs connect (weak in AppKit: the delegate is not retained) ---- */
@implementation NSTextField (OpenDelegate)
- (id)delegate { return [objc_getAssociatedObject(self, @selector(delegate)) nonretainedObjectValue]; }
- (void)setDelegate:(id)d { objc_setAssociatedObject(self, @selector(delegate), [NSValue valueWithNonretainedObject:d], OBJC_ASSOCIATION_RETAIN); }
@end
@implementation NSTabView (OpenDelegate)
- (id)delegate { return [objc_getAssociatedObject(self, @selector(delegate)) nonretainedObjectValue]; }
- (void)setDelegate:(id)d { objc_setAssociatedObject(self, @selector(delegate), [NSValue valueWithNonretainedObject:d], OBJC_ASSOCIATION_RETAIN); }
@end

/* ---- pop-up button: the items are the menu of its cell; a click opens them ---- */
@implementation NSPopUpButton (OpenControls)
- (instancetype)initWithFrame:(CGRect)f pullsDown:(BOOL)pd { self = [self initWithFrame:f]; [self setPullsDown:pd]; return self; }
- (void)drawRect:(CGRect)dirty
{
    CGContextRef cg = CG(); if (!cg) return;
    OpenDrawPopUp(cg, CGRectInset([self bounds], 1, 0), [self titleOfSelectedItem] ?: @"", [self isEnabled]);
}
- (void)mouseDown:(NSEvent *)e
{
    NSArray *a = [self itemTitles]; if (![a count] || ![self isEnabled]) return;
    NSInteger i = OpenPopupMenu(self, a, [self indexOfSelectedItem]);
    if (i < 0) return;
    [self selectItemAtIndex:i]; [self setNeedsDisplay:YES];
    for (NSString *b in @[@"selectedIndex", @"selectedObject", @"selectedTag"]) [self _openBindingCommit:b];
    if ([self action]) [self sendAction:[self action] to:[self target]];
}
@end

/* ---- matrix (the radio group of a nib): the cells are NSButtonCells laid out from the top left ---- */
@implementation NSMatrix (OpenControls)
- (BOOL)isFlipped { return YES; }
- (NSInteger)selectedTag { NSCell *c = [self selectedCell]; return c ? [c tag] : -1; }
- (void)drawRect:(CGRect)dirty
{
    CGContextRef cg = CG(); if (!cg) return;
    NSSize cs = [self cellSize], is = [self intercellSpacing];
    for (NSInteger r = 0; r < [self numberOfRows]; r++)
        for (NSInteger c = 0; c < [self numberOfColumns]; c++) {
            NSButtonCell *cell = [self cellAtRow:r column:c];
            if (![cell isKindOfClass:[NSButtonCell class]]) continue;
            CGRect f = CGRectMake(c * (cs.width + is.width), r * (cs.height + is.height), cs.width, cs.height);
            OpenDrawCheck(cg, CGRectMake(f.origin.x + 1, f.origin.y + (f.size.height - 16) / 2, 16, 16), [cell _openButtonType] == NSButtonTypeRadio, cell == [self selectedCell]);
            NSString *t = [cell title];
            NSDictionary *at = @{ NSFontAttributeName: [cell font] ?: [NSFont systemFontOfSize:13], NSForegroundColorAttributeName: [NSColor colorWithCalibratedWhite:1 alpha:[self isEnabled] ? 0.85 : 0.35] };
            CGSize ts = [t sizeWithAttributes:at];
            [t drawAtPoint:CGPointMake(f.origin.x + 24, f.origin.y + (f.size.height - ts.height) / 2) withAttributes:at];
        }
}
- (void)mouseDown:(NSEvent *)e
{
    if (![self isEnabled]) return;
    CGPoint p = OpenViewPoint(self, [e locationInWindow]);
    NSSize cs = [self cellSize], is = [self intercellSpacing];
    NSInteger r = (NSInteger)(p.y / (cs.height + is.height)), c = (NSInteger)(p.x / (cs.width + is.width));
    if (r < 0 || c < 0 || r >= [self numberOfRows] || c >= [self numberOfColumns]) return;
    [self selectCellAtRow:r column:c]; [self setNeedsDisplay:YES];
    [self _openBindingCommit:@"selectedTag"];
    NSCell *cell = [self selectedCell];
    if ([cell action]) [self sendAction:[cell action] to:[cell target]];
    else if ([self action]) [self sendAction:[self action] to:[self target]];
}
@end

/* ---- tab view: the tabs as a segmented row at the top, the view of the selected item below ---- */
@implementation NSTabView (OpenControls)
/* flipped, the content 10 pt in from the sides and 33 pt from the top, alignment insets {6, 7, 10, 7} (measured on macOS) */
- (BOOL)isFlipped { return YES; }
- (NSEdgeInsets)alignmentRectInsets { NSEdgeInsets i = { 6, 7, 10, 7 }; return i; }
- (CGRect)contentRect { CGRect b = [self bounds]; return CGRectMake(10, 33, b.size.width - 20, b.size.height - 46); }
- (void)_openShowSelected
{
    NSTabViewItem *sel = [self selectedTabViewItem];
    for (NSTabViewItem *it in [self tabViewItems]) if (it != sel) [[it view] removeFromSuperview];
    NSView *v = [sel view];
    if (v) { [v setFrame:[self contentRect]]; if ([v superview] != self) [self addSubview:v]; }
    [self setNeedsDisplay:YES];
}
- (CGRect)_openTabRect:(NSInteger)i
{
    CGRect b = [self bounds]; NSDictionary *at = @{ NSFontAttributeName: [NSFont systemFontOfSize:13] };
    CGFloat total = 0, x = 0, w = 0;
    NSInteger n = [self numberOfTabViewItems];
    for (NSInteger k = 0; k < n; k++) { CGFloat tw = [[[self tabViewItemAtIndex:k] label] sizeWithAttributes:at].width + 24; if (k < i) x += tw; if (k == i) w = tw; total += tw; }
    return CGRectMake((b.size.width - total) / 2 + x, 6, w, 22);		/* from the top: flipped */
}
- (void)drawRect:(CGRect)dirty
{
    CGContextRef cg = CG(); if (!cg) return;
    for (NSInteger i = 0; i < [self numberOfTabViewItems]; i++) {
        CGRect r = [self _openTabRect:i];
        BOOL sel = [self tabViewItemAtIndex:i] == [self selectedTabViewItem];
        OpenDrawPushButton(cg, r, [[self tabViewItemAtIndex:i] label], sel, YES, NO);
    }
}
- (void)mouseDown:(NSEvent *)e
{
    CGPoint p = OpenViewPoint(self, [e locationInWindow]);
    for (NSInteger i = 0; i < [self numberOfTabViewItems]; i++)
        if (CGRectContainsPoint([self _openTabRect:i], p)) { [self selectTabViewItemAtIndex:i]; [self _openShowSelected]; return; }
}
@end

/* ---- table: the rows of the data source, one line per row, the columns side by side ---- */
static char kTDS, kTDG, kTSel;
@implementation NSTableView (OpenControls)
- (void)setDataSource:(id)d { PUT(self, kTDS, d); }
- (id)dataSource { return STORE(self, kTDS); }
- (void)setDelegate:(id)d { PUT(self, kTDG, d); }
- (id)delegate { return STORE(self, kTDG); }
- (NSInteger)selectedRow { NSNumber *n = STORE(self, kTSel); return n ? [n integerValue] : -1; }
- (CGFloat)_openRowHeight { CGFloat h = [self rowHeight]; return h > 0 ? h : 24; }
- (void)drawRect:(CGRect)dirty
{
    CGContextRef cg = CG(); if (!cg) return;
    id<OpenTableDS> ds = [self dataSource]; CGRect b = [self bounds]; CGFloat rh = [self _openRowHeight];
    NSInteger n = [ds respondsToSelector:@selector(numberOfRowsInTableView:)] ? [ds numberOfRowsInTableView:self] : 0;
    for (NSInteger r = 0; r < n; r++) {
        CGFloat y = b.size.height - (r + 1) * rh;
        CGContextSetRGBFillColor(cg, r == [self selectedRow] ? 63 / 255.0 : (r & 1 ? 38 / 255.0 : 30 / 255.0), r == [self selectedRow] ? 96 / 255.0 : (r & 1 ? 38 / 255.0 : 30 / 255.0), r == [self selectedRow] ? 130 / 255.0 : (r & 1 ? 38 / 255.0 : 30 / 255.0), 1);
        CGContextFillRect(cg, CGRectMake(0, y, b.size.width, rh));
        CGFloat x = 6;
        for (NSTableColumn *c in [self tableColumns]) {
            id v = [ds respondsToSelector:@selector(tableView:objectValueForTableColumn:row:)] ? [ds tableView:self objectValueForTableColumn:c row:r] : nil;
            if (v) Text([v description], CGPointMake(x, y + rh / 2), 13, 0.85);
            x += [c width];
        }
    }
}
- (void)mouseDown:(NSEvent *)e
{
    CGPoint p = [e locationInWindow]; for (NSView *v = self; v && v != [[self window] contentView]; v = [v superview]) p.y -= [v frame].origin.y;
    NSInteger r = (NSInteger)((p.y > 0 ? ([self bounds].size.height - p.y) : 0) / [self _openRowHeight]);
    PUT(self, kTSel, @(r)); [self display];
}
@end
