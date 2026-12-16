/* OpenDisplay.m: the public display path of NSView: displayIfNeeded, display, displayRect:, lockFocus and cacheDisplayInRect:toBitmapImageRep:.  The state (needsDisplay, the dirty rectangle) lives in NSView.m.
 * Behaviour fitted to Apple's by decompiled/test/display_probe.m (workflow window.yml: the same program against Apple's AppKit and this one).  What the probe found on macOS 26:
 *  - a view of a window never draws inside displayIfNeeded / display / displayRect: (the layers are drawn when the transaction commits): the call clears the flag and the window is drawn at the next turn of the run loop;
 *  - a view without a window draws nothing in these calls either (canDraw is NO);
 *  - cacheDisplayInRect: draws synchronously, drawRect: gets the rectangle in the coordinates of each view, a view that the rectangle does not reach is not drawn. */
#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
#import "NSView.h"
#import "NSWindow.h"
#import "NSBitmapImageRep.h"
#import "NSGraphicsContext.h"

extern void OpenDrawViewTreeRect(NSView *v, CGContextRef cg, CGRect dirty);
extern CGContextRef OpenWindowBuffer(NSWindow *w);
extern void OpenWindowFlushBuffer(NSWindow *w);

@interface NSView (OpenDisplayPrivate)
- (NSWindow *)_openDisplayWindow;
@end

@implementation NSView (OpenDisplay)

- (NSWindow *)_openDisplayWindow
{
    NSWindow *w = [self window];
    if (!w && [self respondsToSelector:@selector(_openWindow)]) w = [self performSelector:@selector(_openWindow)];
    return w;
}

- (BOOL)canDraw { return [self _openDisplayWindow] != nil; }

/* the flags go, the window is told that there is something to draw */
- (void)_openDisplayDone:(BOOL)any
{
    NSWindow *w = [self _openDisplayWindow];
    if (any && w) [w _openViewDidDirty];
}
- (void)displayIfNeeded { BOOL any = [self _openTreeNeeds]; [self _openClearDirtyTree]; [self _openDisplayDone:any]; }
- (void)displayIfNeededIgnoringOpacity { [self displayIfNeeded]; }
- (void)display { [self _openClearDirtyTree]; [self _openDisplayDone:YES]; }
- (void)displayRect:(CGRect)rect
{
    CGRect d = [self _openDirtyRect];
    if (!CGRectIsNull(d) && CGRectContainsRect(rect, d)) [self _openClearDirtyTree];
    [self _openDisplayDone:YES];
}
/* the window path has no partial drawing: the flag stays (the probe shows it stays on Apple's too) */
- (void)displayIfNeededInRect:(CGRect)rect { }

#pragma mark - lockFocus

/* the origin of a view in the buffer of its window (bottom left, y up): the content view sits at the origin, a child is placed from the top edge of a flipped parent */
static CGPoint OpenViewOrigin(NSView *v)
{
    CGRect f = [v frame]; NSView *p = [v superview];
    if (!p) return f.origin;
    CGPoint po = OpenViewOrigin(p); CGRect pb = [p bounds];
    return CGPointMake(po.x + f.origin.x, po.y + ([p isFlipped] ? pb.size.height - f.origin.y - f.size.height : f.origin.y));
}

static NSMutableArray *OpenFocusStack(void) { static NSMutableArray *s; if (!s) s = [NSMutableArray array]; return s; }

/* a view that is on the screen draws into the buffer of its window (unlockFocus sends it); any other view into a bitmap of its own size that is dropped at unlockFocus */
- (void)lockFocus
{
    NSWindow *w = [self _openDisplayWindow]; CGContextRef buf = w ? OpenWindowBuffer(w) : NULL, cg = buf, owned = NULL;
    CGRect b = [self bounds];
    if (buf) {
        CGContextSaveGState(buf);
        CGPoint o = OpenViewOrigin(self); CGContextTranslateCTM(buf, o.x, o.y);
        CGContextClipToRect(buf, CGRectMake(0, 0, b.size.width, b.size.height));
    } else {
        size_t pw = (size_t)ceil(b.size.width), ph = (size_t)ceil(b.size.height); if (!pw) pw = 1; if (!ph) ph = 1;
        CGColorSpaceRef cs = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
        owned = cg = CGBitmapContextCreate(NULL, pw, ph, 8, 0, cs, (CGBitmapInfo)kCGImageAlphaPremultipliedFirst | kCGBitmapByteOrder32Little);
        CGColorSpaceRelease(cs);
    }
    if (!cg) return;
    if ([self isFlipped]) { CGContextTranslateCTM(cg, 0, b.size.height); CGContextScaleCTM(cg, 1, -1); }
    NSGraphicsContext *prev = [NSGraphicsContext currentContext];
    [OpenFocusStack() addObject:@[prev ?: (id)[NSNull null], w ?: (id)[NSNull null], [NSValue valueWithPointer:buf], [NSValue valueWithPointer:owned]]];
    [NSGraphicsContext setCurrentContext:[NSGraphicsContext graphicsContextWithCGContext:cg flipped:[self isFlipped]]];
}
- (void)unlockFocus
{
    NSMutableArray *st = OpenFocusStack(); if (![st count]) return;
    NSArray *e = [st lastObject]; [st removeLastObject];
    CGContextRef buf = [e[2] pointerValue], owned = [e[3] pointerValue];
    id w = e[1];
    if (buf) { CGContextRestoreGState(buf); if (w != [NSNull null]) OpenWindowFlushBuffer(w); }
    if (owned) CGContextRelease(owned);
    [NSGraphicsContext setCurrentContext:e[0] == (id)[NSNull null] ? nil : e[0]];
}
- (BOOL)lockFocusIfCanDraw { if (![self canDraw]) return NO; [self lockFocus]; return YES; }

#pragma mark - cacheDisplayInRect:

- (NSBitmapImageRep *)bitmapImageRepForCachingDisplayInRect:(CGRect)rect
{
    CGFloat x0 = floor(CGRectGetMinX(rect)), y0 = floor(CGRectGetMinY(rect)), x1 = ceil(CGRectGetMaxX(rect)), y1 = ceil(CGRectGetMaxY(rect));
    NSWindow *w = [self _openDisplayWindow];
    CGFloat scale = [w respondsToSelector:@selector(backingScaleFactor)] ? [[w valueForKey:@"backingScaleFactor"] doubleValue] : 1; if (scale < 1) scale = 1;
    NSInteger pw = (NSInteger)((x1 - x0) * scale), ph = (NSInteger)((y1 - y0) * scale);
    if (pw <= 0 || ph <= 0) return nil;
    /* the rows are padded to 16 bytes (a width of 22 pixels has 96 bytes per row on Apple's rep, not 88) */
    NSInteger bpr = (pw * 4 + 15) & ~(NSInteger)15;
    return [[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL pixelsWide:pw pixelsHigh:ph bitsPerSample:8 samplesPerPixel:4 hasAlpha:YES isPlanar:NO colorSpaceName:@"NSCalibratedRGBColorSpace" bytesPerRow:bpr bitsPerPixel:32];
}

- (void)cacheDisplayInRect:(CGRect)rect toBitmapImageRep:(NSBitmapImageRep *)rep
{
    [[self _openDisplayWindow] _openFlushPending];
    unsigned char *data = [rep bitmapData]; if (!data || rect.size.width <= 0 || rect.size.height <= 0) return;
    size_t pw = (size_t)[rep pixelsWide], ph = (size_t)[rep pixelsHigh];
    /* the colour space of the bitmap: the window's (sRGB here) for a view of a window, Generic RGB for a view that has none: measured, the bytes of Apple's rep differ by exactly that conversion (red 251 0 7 instead of 255 0 0) */
    CGColorSpaceRef cs = CGColorSpaceCreateWithName([self _openDisplayWindow] ? kCGColorSpaceSRGB : kCGColorSpaceGenericRGB);
    CGContextRef cg = CGBitmapContextCreate(data, pw, ph, 8, (size_t)[rep bytesPerRow], cs, (CGBitmapInfo)kCGImageAlphaPremultipliedLast);
    CGColorSpaceRelease(cs);
    if (!cg) return;
    CGContextClearRect(cg, CGRectMake(0, 0, pw, ph));
    CGContextScaleCTM(cg, (CGFloat)pw / rect.size.width, (CGFloat)ph / rect.size.height);
    CGRect fr = [self frame], b = [self bounds];
    /* the view is drawn at its frame origin by the tree code; the part of it that is wanted must land at the origin of the bitmap (a flipped view counts y from its top edge) */
    CGFloat ty = [self isFlipped] ? b.size.height - (rect.origin.y - b.origin.y) - rect.size.height : rect.origin.y - b.origin.y;
    CGContextTranslateCTM(cg, -fr.origin.x - (rect.origin.x - b.origin.x), -fr.origin.y - ty);
    OpenDrawViewTreeRect(self, cg, rect);
    CGContextRelease(cg);
    /* observed: after the call a view of a window needs display again (the layer was drawn by the side); a view without a window does not */
    if ([self _openDisplayWindow]) [self _openSetNeedsQuiet];
}

@end
