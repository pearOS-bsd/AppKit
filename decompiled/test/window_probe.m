/* window_probe: one program that draws views the way a simple application does, into a bitmap, and prints every pixel.  Built twice: against Apple's AppKit (-framework AppKit) and
 * against this AppKit (the dylib built by open/build-appkit.sh); the two outputs are diffed (tools/pixeldiff.py, workflow window.yml).  Only the public API: the Apple SDK headers
 * are used for both, so a name that ours lacks shows up as an unresolved symbol or an unrecognized selector (printed as "MISSING"), not as a compile error. */
#import <Foundation/Foundation.h>
#if __has_include(<AppKit/AppKit.h>)
#import <AppKit/AppKit.h>
#else
/* pearOS (no Apple SDK): our headers, and the declarations of the public calls that they leave out */
#import "NSApplication.h"
#import "NSWindow.h"
#import "NSView.h"
#import "NSColor.h"
#import "NSBezierPath.h"
#import "NSGraphicsContext.h"
@interface NSBezierPath (ProbeDecl) - (void)fill; - (void)stroke; - (void)addClip; + (void)fillRect:(NSRect)r; + (void)strokeRect:(NSRect)r; + (void)strokeLineFromPoint:(NSPoint)a toPoint:(NSPoint)b; @end
@interface NSView (ProbeDecl) - (void)displayRectIgnoringOpacity:(NSRect)r inContext:(NSGraphicsContext *)c; @end
@interface NSColor (ProbeDecl) + (NSColor *)colorWithDeviceRed:(CGFloat)r green:(CGFloat)g blue:(CGFloat)b alpha:(CGFloat)a; - (void)set; - (void)setFill; - (void)setStroke; @end
void NSRectFill(NSRect r); void NSRectFillUsingOperation(NSRect r, NSInteger op); void NSFrameRect(NSRect r); void NSFrameRectWithWidth(NSRect r, CGFloat w);
enum { NSCompositingOperationSourceOver = 2 };
#endif
#import <objc/runtime.h>
#include <dlfcn.h>

enum { W = 48, H = 36 };
static NSColor *C(CGFloat r, CGFloat g, CGFloat b, CGFloat a) { return [NSColor colorWithDeviceRed:r green:g blue:b alpha:a]; }

@interface ProbeView : NSView { @public int scene; BOOL flip; } @end
@implementation ProbeView
- (BOOL)isFlipped { return flip; }
- (void)drawRect:(NSRect)dirty
{
    [C(0.2, 0.3, 0.4, 1) set]; NSRectFill(self.bounds);
    switch (scene) {
    case 0: /* rectangles: opaque, translucent (NSRectFill copies), source over, a frame */
        [C(1, 0, 0, 1) set]; NSRectFill(NSMakeRect(4, 4, 20, 14));
        [C(0, 0, 1, 0.5) set]; NSRectFill(NSMakeRect(14, 10, 20, 14));
        [C(0, 1, 0, 0.5) set]; NSRectFillUsingOperation(NSMakeRect(8, 20, 24, 10), NSCompositingOperationSourceOver);
        [C(1, 1, 1, 1) set]; NSFrameRect(NSMakeRect(2, 2, 44, 32));
        [C(1, 1, 0, 0.5) set]; NSFrameRectWithWidth(NSMakeRect(30, 20, 14, 12), 3);
        break;
    case 1: { /* paths: fill, even-odd, stroke with width, caps and joins, clip */
        [C(0, 1, 0, 1) setFill]; [C(0, 0, 0, 1) setStroke];
        NSBezierPath *o = [NSBezierPath bezierPathWithOvalInRect:NSMakeRect(3, 3, 24, 18)]; [o fill]; [o setLineWidth:3]; [o stroke];
        NSBezierPath *l = [NSBezierPath bezierPath]; [l moveToPoint:NSMakePoint(30, 6)]; [l lineToPoint:NSMakePoint(44, 10)]; [l lineToPoint:NSMakePoint(32, 26)];
        [l setLineWidth:4]; [l setLineCapStyle:NSLineCapStyleRound]; [l setLineJoinStyle:NSLineJoinStyleRound]; [C(1, 1, 1, 1) setStroke]; [l stroke];
        NSBezierPath *eo = [NSBezierPath bezierPathWithRect:NSMakeRect(4, 24, 20, 10)]; [eo appendBezierPathWithRect:NSMakeRect(8, 26, 8, 6)]; [eo setWindingRule:NSWindingRuleEvenOdd];
        [C(1, 0.5, 0, 1) setFill]; [eo fill];
        break; }
    case 2: { /* clip and graphics state */
        [NSGraphicsContext saveGraphicsState];
        NSBezierPath *c = [NSBezierPath bezierPathWithOvalInRect:NSMakeRect(6, 4, 36, 28)]; [c addClip];
        [C(1, 0, 1, 1) set]; NSRectFill(NSMakeRect(0, 0, 24, 36)); [C(0, 1, 1, 1) set]; NSRectFill(NSMakeRect(24, 0, 24, 36));
        [NSGraphicsContext restoreGraphicsState];
        [C(1, 1, 1, 1) set]; NSRectFill(NSMakeRect(0, 0, 3, 3));
        [NSBezierPath setDefaultLineWidth:2]; [C(0, 0, 0, 1) setStroke]; [NSBezierPath strokeLineFromPoint:NSMakePoint(0, 18) toPoint:NSMakePoint(48, 18)];
        [NSBezierPath fillRect:NSMakeRect(40, 30, 6, 4)]; [NSBezierPath strokeRect:NSMakeRect(2.5, 30.5, 10, 4)];
        break; }
    case 3: /* an asymmetric drawing, for the y axis */
        [C(1, 0, 0, 1) set]; NSRectFill(NSMakeRect(2, 2, 10, 4)); [C(0, 1, 0, 1) set]; NSRectFill(NSMakeRect(2, 2, 4, 20));
        break;
    }
}
@end

@interface ChildView : NSView @end
@implementation ChildView
- (void)drawRect:(NSRect)dirty { [C(1, 1, 0, 1) set]; NSRectFill(self.bounds); [C(0, 0, 0, 1) set]; NSRectFill(NSMakeRect(0, 0, 6, 4)); }
@end

static void dump(const char *name, NSView *view, NSWindow *win)
{
    CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
    CGContextRef cg = CGBitmapContextCreate(NULL, W, H, 8, 0, cs, (CGBitmapInfo)kCGImageAlphaPremultipliedFirst | kCGBitmapByteOrder32Little);
    CGColorSpaceRelease(cs);
    CGContextClearRect(cg, CGRectMake(0, 0, W, H));
    NSGraphicsContext *gc = [NSGraphicsContext graphicsContextWithCGContext:cg flipped:NO];
    [NSGraphicsContext saveGraphicsState]; [NSGraphicsContext setCurrentContext:gc];
    @try { [view displayRectIgnoringOpacity:view.bounds inContext:gc]; } @catch (NSException *e) { printf("EXCEPTION %s %s\n", name, [[e name] UTF8String]); }
    [NSGraphicsContext restoreGraphicsState];
    printf("SCENE %s %d %d\n", name, W, H);
    const uint32_t *px = CGBitmapContextGetData(cg); size_t bpr = CGBitmapContextGetBytesPerRow(cg);
    for (int y = 0; y < H; y++) { for (int x = 0; x < W; x++) printf("%08x", px[y * (bpr / 4) + x]); printf("\n"); }
    CGContextRelease(cg);
}

/* the elements of a path: type and points, so a difference in the curves that make an ellipse can be told from a difference in the rasteriser */
static void paths(void)
{
    NSBezierPath *ps[4] = { [NSBezierPath bezierPathWithOvalInRect:NSMakeRect(3, 3, 24, 18)], [NSBezierPath bezierPathWithRect:NSMakeRect(1, 2, 10, 20)],
        [NSBezierPath bezierPathWithRoundedRect:NSMakeRect(1, 2, 30, 20) xRadius:4 yRadius:5], [NSBezierPath bezierPath] };
    [ps[3] appendBezierPathWithOvalInRect:NSMakeRect(0, 0, 10, 10)];
    for (int i = 0; i < 4; i++) {
        NSBezierPath *p = ps[i];
        printf("PATH %d count %ld lineWidth %g flatness %g miter %g cap %ld join %ld rule %ld\n", i, (long)[p elementCount], [p lineWidth], [p flatness], [p miterLimit], (long)[p lineCapStyle], (long)[p lineJoinStyle], (long)[p windingRule]);
        for (NSInteger e = 0; e < [p elementCount]; e++) {
            NSPoint pt[3] = {{0,0},{0,0},{0,0}}; NSBezierPathElement t = [p elementAtIndex:e associatedPoints:pt];
            printf("PATH %d el %ld type %ld %.9g,%.9g %.9g,%.9g %.9g,%.9g\n", i, (long)e, (long)t, pt[0].x, pt[0].y, pt[1].x, pt[1].y, pt[2].x, pt[2].y);
        }
        NSRect b = [p bounds]; printf("PATH %d bounds %g,%g %g,%g\n", i, b.origin.x, b.origin.y, b.size.width, b.size.height);
    }
}

int main(void)
{
    @autoreleasepool {
        [NSApplication sharedApplication];
        const char *cls[] = { "NSView", "NSWindow", "NSBezierPath", "NSColor", "NSGraphicsContext" };
        for (int i = 0; i < 5; i++) fprintf(stderr, "IMAGE %s %s\n", cls[i], class_getImageName(objc_getClass(cls[i])) ?: "?");
        paths();
        for (int flip = 0; flip < 2; flip++) for (int s = 0; s < 4; s++) {
            NSWindow *win = [[NSWindow alloc] initWithContentRect:NSMakeRect(100, 100, W, H) styleMask:NSWindowStyleMaskBorderless backing:NSBackingStoreBuffered defer:YES];
            ProbeView *v = [[ProbeView alloc] initWithFrame:NSMakeRect(0, 0, W, H)]; v->scene = s; v->flip = flip;
            [win setContentView:v];
            char nm[32]; snprintf(nm, sizeof nm, "scene%d%s", s, flip ? "-flipped" : "");
            dump(nm, v, win);
        }
        { /* nested views: a child at an offset, and a flipped parent with a child */
            for (int flip = 0; flip < 2; flip++) {
                NSWindow *win = [[NSWindow alloc] initWithContentRect:NSMakeRect(100, 100, W, H) styleMask:NSWindowStyleMaskBorderless backing:NSBackingStoreBuffered defer:YES];
                ProbeView *v = [[ProbeView alloc] initWithFrame:NSMakeRect(0, 0, W, H)]; v->scene = 3; v->flip = flip;
                ChildView *c = [[ChildView alloc] initWithFrame:NSMakeRect(20, 10, 22, 16)]; [v addSubview:c];
                ChildView *c2 = [[ChildView alloc] initWithFrame:NSMakeRect(2, 2, 10, 8)]; [c addSubview:c2];
                [win setContentView:v];
                dump(flip ? "nested-flipped" : "nested", v, win);
            }
        }
    }
    { unsigned long *calls = dlsym(RTLD_DEFAULT, "pcg_calls"); fprintf(stderr, calls ? "OVERRIDE ours-loaded calls=%lu\n" : "OVERRIDE apple-only\n", calls ? *calls : 0UL); }	/* our CoreGraphics counts its calls (CoreGraphics repository) */
    return 0;
}
