/* OpenRuler.m — the rulers of a scroll view and the paragraph ruler of a text view: toggleRuler:, updateRuler, the markers of
 * the indents and tab stops, dragging them, the hash marks (test/ruler_probe.m follows Apple's AppKit: 62 pt high, rule 17,
 * markers 15, accessory view 30, markers at location + the 5 pt line fragment padding).
 * Differences: the clip view is made shorter (AppKit keeps its frame and insets it); the accessory view has the alignment
 * buttons only (no Styles, Spacing and Lists menus); no vertical ruler. */
#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import "NSView.h"
#import "NSScrollView.h"
#import "NSTextView.h"
#import "NSRulerView.h"
#import "NSRulerMarker.h"
#import "NSGraphicsContext.h"
#import "NSColor.h"
#import "NSFont.h"
#import "NSEvent.h"
#import "NSParagraphStyle.h"
#import "NSTextTab.h"

@interface NSView (OpenEnclosingDecl)
- (NSScrollView *)enclosingScrollView;
@end

#define PADDING 5.0
extern CGPoint OpenViewPoint(NSView *view, CGPoint windowPoint);
extern NSString *const NSFontAttributeName, *const NSForegroundColorAttributeName;
@interface NSString (OpenRulerDraw)
- (CGSize)sizeWithAttributes:(NSDictionary *)a;
- (void)drawAtPoint:(CGPoint)p withAttributes:(NSDictionary *)a;
@end
@interface NSObject (OpenRulerText)
- (NSString *)string;
- (id)textStorage;
- (NSRange)selectedRange;
- (NSDictionary *)typingAttributes;
- (void)setTypingAttributes:(NSDictionary *)a;
- (BOOL)isRichText;
- (BOOL)isFindBarVisible;
- (NSView *)findBarView;
- (void)_openEdited;
- (void)alignLeft:(id)sender;
- (void)alignCenter:(id)sender;
- (void)alignRight:(id)sender;
- (void)alignJustified:(id)sender;
- (NSAttributedString *)attributedSubstringFromRange:(NSRange)r;
@end

static CGContextRef CG(void) { return [[NSGraphicsContext currentContext] CGContext]; }
static void Fill(CGContextRef cg, CGRect r, CGFloat white, CGFloat alpha) { CGContextSetRGBFillColor(cg, white, white, white, alpha); CGContextFillRect(cg, r); }

/* the four alignment buttons over the ruler of a text view */
@interface OpenRulerAccessory : NSView { @public __weak NSView *client; } @end
@implementation OpenRulerAccessory
- (BOOL)isFlipped { return YES; }
- (void)drawRect:(CGRect)dirty
{
    CGContextRef cg = CG(); if (!cg) return;
    for (int k = 0; k < 4; k++) {
        CGRect r = CGRectMake(8 + k * 33, 5, 32, 20);
        Fill(cg, r, 1, 0.08);
        for (int l = 0; l < 4; l++) {		/* left, centre, right, justified */
            CGFloat w = k == 3 || !(l & 1) ? 14 : 9;
            CGFloat x = k == 0 || k == 3 ? r.origin.x + 9 : k == 1 ? r.origin.x + 9 + (14 - w) / 2 : r.origin.x + 9 + (14 - w);
            Fill(cg, CGRectMake(x, r.origin.y + 5 + l * 3, w, 1), 1, 0.85);
        }
    }
}
- (void)mouseDown:(NSEvent *)e
{
    CGPoint p = OpenViewPoint(self, [e locationInWindow]);
    int k = (int)floor((p.x - 8) / 33);
    if (k == 0) [(id)client alignLeft:self]; else if (k == 1) [(id)client alignCenter:self];
    else if (k == 2) [(id)client alignRight:self]; else if (k == 3) [(id)client alignJustified:self];
}
@end

/* ---- the ruler view ---- */
static char kDragged;

@interface NSRulerView (OpenDrawing)
- (CGRect)_openMarkerRect:(NSRulerMarker *)m;
@end
@implementation NSRulerView (OpenDrawing)
- (BOOL)isFlipped { return YES; }
- (CGSize)_openMarkerSize:(NSRulerMarker *)m
{
    id o = [m representedObject];
    if (![o isKindOfClass:[NSString class]]) return CGSizeMake(6, 9);
    return [o isEqual:@"NSFirstLineHeadIndentRulerMarkerTag"] ? CGSizeMake(9, 10) : CGSizeMake(9, 6);
}
- (CGRect)_openMarkerRect:(NSRulerMarker *)m
{
    CGSize s = [self _openMarkerSize:m]; CGPoint o = [m imageOrigin];
    return CGRectMake([m markerLocation] - o.x, [self baselineLocation] - (s.height - o.y), s.width, s.height);
}
- (void)drawRect:(CGRect)dirty
{
    CGContextRef cg = CG(); if (!cg) return;
    CGRect b = [self bounds];
    CGFloat base = [self baselineLocation], zero = [self originOffset];
    Fill(cg, b, 30 / 255.0, 1);
    Fill(cg, CGRectMake(0, b.size.height - 1, b.size.width, 1), 1, 0.15);
    Fill(cg, CGRectMake(0, base, b.size.width, 1), 1, 0.2);
    BOOL inches = [[self measurementUnits] isEqual:@"Inches"];
    CGFloat unit = inches ? 72.0 : 72.0 / 2.54; int parts = inches ? 8 : 4;
    NSDictionary *at = @{ NSFontAttributeName: [NSFont systemFontOfSize:9], NSForegroundColorAttributeName: [NSColor colorWithCalibratedWhite:1 alpha:0.6] };
    for (int i = 0; zero + i * unit / parts < b.size.width; i++) {
        CGFloat x = floor(zero + i * unit / parts);
        CGFloat h = i % parts == 0 ? 7 : i % (parts / 2) == 0 ? 5 : 3;
        Fill(cg, CGRectMake(x, b.size.height - 1 - h, 1, h), 1, 0.45);
        if (i && i % parts == 0) [[NSString stringWithFormat:@"%d", i / parts] drawAtPoint:CGPointMake(x + 2, base + 1) withAttributes:at];
    }
    for (NSRulerMarker *m in [self markers]) {		/* indents: triangles (the first line one with a stem); tab stops: a corner */
        CGRect r = [self _openMarkerRect:m];
        id o = [m representedObject];
        CGContextSetRGBFillColor(cg, 0.29, 0.62, 1, 1);
        if ([o isKindOfClass:[NSString class]]) {
            if (r.size.height > 6) { CGContextFillRect(cg, CGRectMake(r.origin.x, r.origin.y, r.size.width, r.size.height - 6)); r.origin.y += r.size.height - 6; r.size.height = 6; }
            CGContextBeginPath(cg);
            CGContextMoveToPoint(cg, CGRectGetMinX(r), CGRectGetMinY(r)); CGContextAddLineToPoint(cg, CGRectGetMaxX(r), CGRectGetMinY(r));
            CGContextAddLineToPoint(cg, CGRectGetMidX(r), CGRectGetMaxY(r)); CGContextClosePath(cg); CGContextFillPath(cg);
        } else {
            CGContextFillRect(cg, CGRectMake([m markerLocation], r.origin.y, 2, r.size.height));
            CGContextFillRect(cg, CGRectMake(r.origin.x, CGRectGetMaxY(r) - 2, r.size.width, 2));
        }
    }
}
- (void)mouseDown:(NSEvent *)e
{
    CGPoint p = OpenViewPoint(self, [e locationInWindow]);
    NSRulerMarker *hit = nil;
    for (NSRulerMarker *m in [self markers]) if (CGRectContainsPoint(CGRectInset([self _openMarkerRect:m], -2, -1), p)) hit = m;	/* the last drawn is on top */
    if (!hit && p.y >= [self reservedThicknessForAccessoryView] && [[self clientView] isKindOfClass:[NSTextView class]]) {	/* a click adds a left tab stop */
        hit = [[NSRulerMarker alloc] initWithRulerView:self markerLocation:p.x image:nil imageOrigin:CGPointZero];
        [hit setRepresentedObject:[[NSTextTab alloc] initWithTextAlignment:NSTextAlignmentLeft location:p.x - [self originOffset] options:@{}]];
        [self addMarker:hit];
    }
    objc_setAssociatedObject(self, &kDragged, hit, OBJC_ASSOCIATION_RETAIN);
    [self setNeedsDisplay:YES];
}
- (void)mouseDragged:(NSEvent *)e
{
    NSRulerMarker *m = objc_getAssociatedObject(self, &kDragged); if (!m || ![m isMovable]) return;
    CGPoint p = OpenViewPoint(self, [e locationInWindow]);
    [m setMarkerLocation:MAX([self originOffset], MIN(p.x, [self bounds].size.width - PADDING))];
    [self setNeedsDisplay:YES];
}
- (void)mouseUp:(NSEvent *)e
{
    NSRulerMarker *m = objc_getAssociatedObject(self, &kDragged); if (!m) return;
    objc_setAssociatedObject(self, &kDragged, nil, OBJC_ASSOCIATION_RETAIN);
    CGPoint p = OpenViewPoint(self, [e locationInWindow]);
    BOOL removed = [[m representedObject] isKindOfClass:[NSTextTab class]] && (p.y < 0 || p.y > [self bounds].size.height);	/* a tab stop dragged off goes */
    if (removed) [self removeMarker:m];
    id client = [self clientView];
    if ([client respondsToSelector:@selector(_openApplyRuler:)]) [client performSelector:@selector(_openApplyRuler:) withObject:self];
    [self setNeedsDisplay:YES];
}
@end

/* ---- the scroll view ---- */
static char kRulers, kVisible;
static Class gRulerClass;

@implementation NSScrollView (OpenRuler)
+ (Class)rulerViewClass { return gRulerClass ?: [NSRulerView class]; }
+ (void)setRulerViewClass:(Class)c { gRulerClass = c; }
- (NSRulerView *)horizontalRulerView
{
    NSRulerView *r = objc_getAssociatedObject(self, &kRulers);
    if (!r && [self hasHorizontalRuler]) {
        r = [[[[self class] rulerViewClass] alloc] initWithScrollView:self orientation:NSHorizontalRuler];
        objc_setAssociatedObject(self, &kRulers, r, OBJC_ASSOCIATION_RETAIN);
    }
    return r;
}
- (void)setHorizontalRulerView:(NSRulerView *)r
{
    [(NSView *)objc_getAssociatedObject(self, &kRulers) removeFromSuperview];
    objc_setAssociatedObject(self, &kRulers, r, OBJC_ASSOCIATION_RETAIN);
    [self _openTile];
}
- (BOOL)rulersVisible { return [objc_getAssociatedObject(self, &kVisible) boolValue]; }
- (void)setRulersVisible:(BOOL)flag
{
    objc_setAssociatedObject(self, &kVisible, @(flag), OBJC_ASSOCIATION_RETAIN);
    if (!flag) [(NSView *)objc_getAssociatedObject(self, &kRulers) removeFromSuperview];
    [self _openTile];
}
/* what the bars at the top take from the clip view: the find bar, and the ruler below it */
- (CGFloat)_openTopInset
{
    CGFloat find = [self respondsToSelector:@selector(isFindBarVisible)] && [(id)self isFindBarVisible] ? [[(id)self findBarView] frame].size.height : 0;
    NSRulerView *r = [self rulersVisible] ? [self horizontalRulerView] : nil;
    if (!r) return find;
    CGSize s = [self frame].size; CGFloat h = [r requiredThickness];
    [r setFrame:CGRectMake(0, [self isFlipped] ? find : s.height - find - h, s.width, h)];
    [r setAutoresizingMask:2 /* width */ | ([self isFlipped] ? 32 : 8) /* stays at the top */];
    if ([r superview] != self) [self addSubview:r];
    [[r accessoryView] setFrame:CGRectMake(0, 0, s.width, [r reservedThicknessForAccessoryView])];
    [r setNeedsDisplay:YES];
    return find + h;
}
@end

@implementation NSView (OpenEnclosing)
- (NSScrollView *)enclosingScrollView
{
    for (NSView *v = [self superview]; v; v = [v superview]) if ([v isKindOfClass:[NSScrollView class]]) return (NSScrollView *)v;
    return nil;
}
@end

/* ---- the text view ---- */
@implementation NSTextView (OpenRuler)
- (void)toggleRuler:(id)sender
{
    if ([self isRulerVisible] || [self usesRuler]) [self setRulerVisible:![self isRulerVisible]];
}
- (void)_openShowRuler
{
    NSScrollView *s = [self enclosingScrollView];
    BOOL show = [self isRulerVisible];
    if (show) [s setHasHorizontalRuler:YES];
    [s setRulersVisible:show];
    if (show) [self updateRuler];
    [s setNeedsDisplay:YES];
}
- (NSParagraphStyle *)_openRulerStyle
{
    NSRange r = [(id)self selectedRange];
    id ts = [(id)self textStorage];
    NSDictionary *a = nil;
    if ([ts length]) a = [ts attributesAtIndex:MIN(r.location, [ts length] - 1) effectiveRange:NULL];
    else a = [(id)self typingAttributes];
    return a[@"NSParagraphStyle"] ?: [NSParagraphStyle defaultParagraphStyle];
}
- (void)updateRuler
{
    NSScrollView *s = [self enclosingScrollView];
    NSRulerView *r = [s rulersVisible] ? [s horizontalRulerView] : nil;
    if (!r || objc_getAssociatedObject(r, &kDragged)) return;
    NSParagraphStyle *p = [self _openRulerStyle];
    CGFloat width = [self bounds].size.width;
    /* the locale's measurement system (macOS does not take AppleMeasurementUnits from the application's own defaults) */
    NSString *units = [[[NSLocale currentLocale] objectForKey:NSLocaleUsesMetricSystem] boolValue] ? @"Centimeters" : @"Inches";
    NSArray *key = @[ @([p headIndent]), @([p tailIndent]), @([p firstLineHeadIndent]), [p tabStops] ?: @[], @(width), units ];
    if ([r clientView] == self && [objc_getAssociatedObject(r, @selector(updateRuler)) isEqual:key]) return;
    objc_setAssociatedObject(r, @selector(updateRuler), key, OBJC_ASSOCIATION_RETAIN);

    [r setClientView:self];
    [r setMeasurementUnits:units];
    [r setOriginOffset:PADDING];
    if (![[r accessoryView] isKindOfClass:[OpenRulerAccessory class]]) {
        OpenRulerAccessory *acc = [[OpenRulerAccessory alloc] initWithFrame:CGRectMake(0, 0, width, 30)];
        acc->client = self;
        [r setAccessoryView:acc];
        [r setReservedThicknessForAccessoryView:30];
        [r addSubview:acc];
        [s setRulersVisible:YES];		/* the ruler is higher now */
    }
    NSMutableArray *markers = [NSMutableArray array];
    void (^add)(CGFloat, CGFloat, id) = ^(CGFloat at, CGFloat originX, id object) {
        NSRulerMarker *m = [[NSRulerMarker alloc] initWithRulerView:r markerLocation:at image:nil imageOrigin:CGPointMake(originX, 0)];
        [m setRepresentedObject:object]; [markers addObject:m];
    };
    CGFloat tail = [p tailIndent];
    add([p headIndent] + PADDING, 4, @"NSHeadIndentRulerMarkerTag");
    add(tail > 0 ? tail + PADDING : width - PADDING + tail, 4, @"NSTailIndentRulerMarkerTag");
    add([p firstLineHeadIndent] + PADDING, 4, @"NSFirstLineHeadIndentRulerMarkerTag");
    for (NSTextTab *t in [p tabStops]) add([t location] + PADDING, [t alignment] == NSTextAlignmentRight ? 5 : [t alignment] == NSTextAlignmentCenter ? 3 : 0, t);
    [r setMarkers:markers];
    [r setNeedsDisplay:YES];
}
/* a marker was moved, added or taken away: the paragraphs of the selection get the style the ruler shows */
- (void)_openApplyRuler:(NSRulerView *)r
{
    id ts = [(id)self textStorage];
    NSMutableParagraphStyle *p = [[self _openRulerStyle] mutableCopy];
    NSMutableArray *tabs = [NSMutableArray array];
    CGFloat width = [self bounds].size.width;
    for (NSRulerMarker *m in [r markers]) {
        id o = [m representedObject]; CGFloat at = [m markerLocation] - PADDING;
        if ([o isKindOfClass:[NSTextTab class]]) [tabs addObject:[[NSTextTab alloc] initWithTextAlignment:[(NSTextTab *)o alignment] location:at options:@{}]];
        else if ([o isEqual:@"NSHeadIndentRulerMarkerTag"]) [p setHeadIndent:at];
        else if ([o isEqual:@"NSFirstLineHeadIndentRulerMarkerTag"]) [p setFirstLineHeadIndent:at];
        else if ([p tailIndent] > 0 || [m markerLocation] < width - PADDING) [p setTailIndent:at];
    }
    [tabs sortUsingComparator:^NSComparisonResult(NSTextTab *a, NSTextTab *b) { return [a location] < [b location] ? NSOrderedAscending : NSOrderedDescending; }];
    [p setTabStops:tabs];
    NSRange range = [(id)self isRichText] ? [[(id)self string] paragraphRangeForRange:[(id)self selectedRange]] : NSMakeRange(0, [ts length]);
    if (range.length) {
        [ts addAttribute:@"NSParagraphStyle" value:p range:range];
        [(id)self _openEdited];
    } else {
        NSMutableDictionary *t = [[(id)self typingAttributes] mutableCopy];
        t[@"NSParagraphStyle"] = p; [(id)self setTypingAttributes:t];
    }
    objc_setAssociatedObject(r, @selector(updateRuler), nil, OBJC_ASSOCIATION_RETAIN);
    [self updateRuler];
}
@end
