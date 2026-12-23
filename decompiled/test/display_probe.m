/* display_probe: the public display path of NSView (needsDisplay, setNeedsDisplayInRect:, displayIfNeeded, display, displayRect:, lockFocus, cacheDisplayInRect:toBitmapImageRep:)
 * run against Apple's AppKit and against this one; the DISP lines are diffed as text and the cached bitmaps as pixels (tools/pixeldiff.py).  Same rules as window_probe.m. */
#import <Foundation/Foundation.h>
#import "probe_compat.h"
#import <objc/runtime.h>
#include <dlfcn.h>

static int draws; static NSRect lastRect; static int nrects; static NSRect rects[16];
static NSString *R(NSRect r) { return [NSString stringWithFormat:@"%g,%g,%g,%g", r.origin.x, r.origin.y, r.size.width, r.size.height]; }
static const char *TAG = "-";
#define DISP(...) do { printf("DISP %s ", TAG); printf(__VA_ARGS__); printf("\n"); } while (0)
static NSColor *C(CGFloat r, CGFloat g, CGFloat b, CGFloat a) { return [NSColor colorWithDeviceRed:r green:g blue:b alpha:a]; }

@interface PView : NSView @end
@implementation PView
- (void)drawRect:(NSRect)dirty
{
    draws++; lastRect = dirty;
    const NSRect *rr = NULL; NSInteger n = 0; [self getRectsBeingDrawn:&rr count:&n]; nrects = (int)n; for (int i = 0; i < n && i < 16; i++) rects[i] = rr[i];
    [C(0.2, 0.3, 0.4, 1) set]; NSRectFill(self.bounds);
    [C(1, 0, 0, 1) set]; NSRectFill(NSMakeRect(4, 4, 20, 14));
    [C(0, 1, 0, 1) set]; NSRectFill(NSMakeRect(2, 2, 4, 20));
}
@end

static void reset(void) { draws = 0; lastRect = NSZeroRect; nrects = -1; }
static void state(const char *tag, NSView *v)
{
    DISP("%s needsDisplay %d draws %d lastRect %s nrects %d first %s", tag, (int)[v needsDisplay], draws, [R(lastRect) UTF8String], nrects, nrects > 0 ? [R(rects[0]) UTF8String] : "-");
}
static void cachedump(const char *name, NSView *v, NSRect r)
{
    NSBitmapImageRep *rep = [v bitmapImageRepForCachingDisplayInRect:r];
    DISP("%s rep %s wide %ld high %ld bpp %ld spp %ld bps %ld bpr %ld alpha %d planar %d", name, rep ? "yes" : "nil", (long)[rep pixelsWide], (long)[rep pixelsHigh], (long)[rep bitsPerPixel],
         (long)[rep samplesPerPixel], (long)[rep bitsPerSample], (long)[rep bytesPerRow], (int)[rep hasAlpha], (int)[rep isPlanar]);
    if (!rep) return;
    memset([rep bitmapData], 0, (size_t)[rep bytesPerRow] * [rep pixelsHigh]);
    reset(); [v cacheDisplayInRect:r toBitmapImageRep:rep];
    DISP("%s cached draws %d lastRect %s needsDisplay %d", name, draws, [R(lastRect) UTF8String], (int)[v needsDisplay]);
    printf("SCENE %s-%s %ld %ld\n", TAG, name, (long)[rep pixelsWide], (long)[rep pixelsHigh]);
    for (NSInteger y = 0; y < [rep pixelsHigh]; y++) { for (NSInteger x = 0; x < [rep pixelsWide]; x++) { const unsigned char *p = [rep bitmapData] + y * [rep bytesPerRow] + x * ([rep bitsPerPixel] / 8); printf("%02x%02x%02x%02x", p[0], p[1], p[2], p[3]); } printf("\n"); }
}

int main(void)
{
    @autoreleasepool {
        [NSApplication sharedApplication];
        const char *cls[] = { "NSView", "NSWindow", "NSBitmapImageRep" };
        for (int i = 0; i < 3; i++) fprintf(stderr, "IMAGE %s %s\n", cls[i], class_getImageName(objc_getClass(cls[i])) ?: "?");
        @try {
            TAG = "loose";
            PView *loose = [[PView alloc] initWithFrame:NSMakeRect(0, 0, 40, 30)];
            DISP("loose needsDisplay %d canDraw %d window %d", (int)[loose needsDisplay], (int)[loose canDraw], [loose window] != nil);
            reset(); [loose display]; state("loose display", loose);
            reset(); [loose setNeedsDisplay:YES]; [loose displayIfNeeded]; state("loose setNeeds+displayIfNeeded", loose);
            DISP("loose lockFocusIfCanDraw %d", (int)[loose lockFocusIfCanDraw]);
            cachedump("cache-loose", loose, loose.bounds);

        for (int vis = 0; vis < 2; vis++) { TAG = vis ? "visible" : "invisible";
            NSWindow *win = [[NSWindow alloc] initWithContentRect:NSMakeRect(100, 100, 48, 36) styleMask:NSWindowStyleMaskBorderless backing:NSBackingStoreBuffered defer:NO]; [win setReleasedWhenClosed:NO];
            if (vis) { [win orderBack:nil]; [win setReleasedWhenClosed:NO]; [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.3]]; }
            PView *v = [[PView alloc] initWithFrame:NSMakeRect(0, 0, 48, 36)]; [win setContentView:v];
            DISP("initial needsDisplay %d canDraw %d visible %d", (int)[v needsDisplay], (int)[v canDraw], (int)[win isVisible]);
            reset(); [v displayIfNeeded]; state("displayIfNeeded initial", v);
            reset(); [v setNeedsDisplay:YES]; DISP("after setNeedsDisplay needsDisplay %d", (int)[v needsDisplay]);
            [v setNeedsDisplay:NO]; DISP("after setNeedsDisplay:NO needsDisplay %d", (int)[v needsDisplay]);
            [v setNeedsDisplayInRect:NSMakeRect(10, 10, 8, 6)]; DISP("after rect needsDisplay %d needsToDraw inside %d outside %d partial %d whole %d", (int)[v needsDisplay],
                (int)[v needsToDrawRect:NSMakeRect(12, 12, 2, 2)], (int)[v needsToDrawRect:NSMakeRect(30, 20, 4, 4)], (int)[v needsToDrawRect:NSMakeRect(16, 14, 20, 20)], (int)[v needsToDrawRect:v.bounds]);
            reset(); [v displayIfNeeded]; state("displayIfNeeded after rect", v);
            [v setNeedsDisplayInRect:NSMakeRect(2, 2, 4, 4)]; [v setNeedsDisplayInRect:NSMakeRect(30, 20, 6, 6)];
            reset(); [v displayIfNeeded]; state("displayIfNeeded two rects", v);
            [v setNeedsDisplayInRect:NSMakeRect(-5, -5, 10, 10)];
            reset(); [v displayIfNeeded]; state("displayIfNeeded clipped rect", v);
            reset(); [v displayRect:NSMakeRect(20, 10, 10, 10)]; state("displayRect", v);
            reset(); [v displayIfNeededInRect:NSMakeRect(20, 10, 10, 10)]; state("displayIfNeededInRect clean", v);
            [v setNeedsDisplay:YES]; reset(); [v displayIfNeededInRect:NSMakeRect(20, 10, 10, 10)]; state("displayIfNeededInRect dirty", v);
            reset(); [v display]; state("display", v);
            [v setNeedsDisplayInRect:NSMakeRect(1, 1, 3, 3)]; reset(); [v displayIfNeededIgnoringOpacity]; state("displayIfNeededIgnoringOpacity", v);
            DISP("lockFocusIfCanDraw %d", (int)[v lockFocusIfCanDraw]);
            DISP("current context after lockFocus %d", [NSGraphicsContext currentContext] != nil);
            if ([NSGraphicsContext currentContext]) [v unlockFocus];

            NSView *child = [[PView alloc] initWithFrame:NSMakeRect(20, 10, 22, 16)]; [v addSubview:child];
            [v setNeedsDisplay:NO]; [child setNeedsDisplay:NO];
            [child setNeedsDisplayInRect:NSMakeRect(2, 2, 5, 5)];
            DISP("child dirty: child %d parent %d window-level %d", (int)[child needsDisplay], (int)[v needsDisplay], (int)[win viewsNeedDisplay]);
            reset(); [v displayIfNeeded]; state("parent displayIfNeeded with dirty child", child);
            DISP("child after: child %d parent %d window-level %d", (int)[child needsDisplay], (int)[v needsDisplay], (int)[win viewsNeedDisplay]);
            cachedump("cache-whole", v, v.bounds);
            cachedump("cache-part", v, NSMakeRect(10, 6, 24, 20));
            cachedump("cache-child", child, child.bounds);
            [win setContentView:nil]; [win close];
        }
        } @catch (NSException *e) { printf("EXCEPTION %s %s\n", [[e name] UTF8String], [[e reason] UTF8String]); }
    }
    { unsigned long *calls = dlsym(RTLD_DEFAULT, "pcg_calls"); fprintf(stderr, calls ? "OVERRIDE ours-loaded calls=%lu\n" : "OVERRIDE apple-only\n", calls ? *calls : 0UL); }
    return 0;
}
