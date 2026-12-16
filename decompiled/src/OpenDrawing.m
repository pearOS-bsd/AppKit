/* OpenDrawing.m: the drawing calls of a program that draws its own views (NSRectFill and the other rectangle functions, NSBezierPath fill / stroke / clip, NSView display into a
 * context).  Everything goes to the CGContext of the current NSGraphicsContext, so it runs on whatever CoreGraphics is loaded (Apple's, or ours).  Behaviour fitted to Apple's
 * by decompiled/test/window_probe.m (workflow window.yml): the same program against Apple's AppKit and against this one, pixel for pixel. */
#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
#import "NSBezierPath.h"
#import "NSGraphicsContext.h"
#import "NSView.h"
#import "NSColor.h"

extern void OpenDrawViewTree(NSView *v, CGContextRef cg);

static CGContextRef OpenCurrentCG(void) { return [[NSGraphicsContext currentContext] CGContext]; }

/* NSCompositingOperation -> CGBlendMode (the two enumerations are not in the same order) */
static CGBlendMode OpenBlendMode(NSInteger op)
{
    switch (op) {
        case 0: return kCGBlendModeClear;
        case 1: return kCGBlendModeCopy;
        case 2: return kCGBlendModeNormal;
        case 3: return kCGBlendModeSourceIn;
        case 4: return kCGBlendModeSourceOut;
        case 5: return kCGBlendModeSourceAtop;
        case 6: return kCGBlendModeDestinationOver;
        case 7: return kCGBlendModeDestinationIn;
        case 8: return kCGBlendModeDestinationOut;
        case 9: return kCGBlendModeDestinationAtop;
        case 10: return kCGBlendModeXOR;
        case 11: return kCGBlendModePlusDarker;
        case 13: return kCGBlendModePlusLighter;
        default: if (op >= 25 && op <= 40) return (CGBlendMode)(op - 25 + kCGBlendModeMultiply); return kCGBlendModeNormal;
    }
}

void NSRectFillUsingOperation(CGRect r, NSInteger op)
{
    CGContextRef cg = OpenCurrentCG(); if (!cg) return;
    CGContextSaveGState(cg); CGContextSetBlendMode(cg, OpenBlendMode(op)); CGContextFillRect(cg, r); CGContextRestoreGState(cg);
}
void NSRectFill(CGRect r) { NSRectFillUsingOperation(r, 1); }		/* NSCompositingOperationCopy, as Apple's */

void NSRectFillListUsingOperation(const CGRect *rects, NSInteger n, NSInteger op)
{
    CGContextRef cg = OpenCurrentCG(); if (!cg || n <= 0) return;
    CGContextSaveGState(cg); CGContextSetBlendMode(cg, OpenBlendMode(op)); CGContextFillRects(cg, rects, (size_t)n); CGContextRestoreGState(cg);
}
void NSRectFillList(const CGRect *rects, NSInteger n) { NSRectFillListUsingOperation(rects, n, 1); }

/* the frame lies inside the rectangle; the four pieces do not overlap */
void NSFrameRectWithWidthUsingOperation(CGRect r, CGFloat w, NSInteger op)
{
    if (w <= 0 || r.size.width <= 0 || r.size.height <= 0) return;
    CGFloat tw = w > r.size.width / 2 ? r.size.width / 2 : w, th = w > r.size.height / 2 ? r.size.height / 2 : w;
    CGRect p[4] = {
        CGRectMake(r.origin.x, r.origin.y, r.size.width, th),
        CGRectMake(r.origin.x, r.origin.y + r.size.height - th, r.size.width, th),
        CGRectMake(r.origin.x, r.origin.y + th, tw, r.size.height - 2 * th),
        CGRectMake(r.origin.x + r.size.width - tw, r.origin.y + th, tw, r.size.height - 2 * th),
    };
    NSRectFillListUsingOperation(p, 4, op);
}
void NSFrameRectWithWidth(CGRect r, CGFloat w) { NSFrameRectWithWidthUsingOperation(r, w, 1); }
void NSFrameRect(CGRect r) { NSFrameRectWithWidthUsingOperation(r, 1, 1); }

void NSRectClip(CGRect r) { CGContextRef cg = OpenCurrentCG(); if (cg) CGContextClipToRect(cg, r); }

@implementation NSBezierPath (OpenDrawing)
- (void)_openLoadLineState:(CGContextRef)cg
{
    CGContextSetLineWidth(cg, [self lineWidth]);
    CGContextSetLineCap(cg, (CGLineCap)[self lineCapStyle]);
    CGContextSetLineJoin(cg, (CGLineJoin)[self lineJoinStyle]);
    CGContextSetMiterLimit(cg, [self miterLimit]);
    CGContextSetFlatness(cg, [self flatness]);
}
- (void)fill
{
    CGContextRef cg = OpenCurrentCG(); if (!cg || [self isEmpty]) return;
    CGContextSaveGState(cg); CGContextSetFlatness(cg, [self flatness]); CGContextAddPath(cg, [self CGPath]);
    if ([self windingRule] == 1) CGContextEOFillPath(cg); else CGContextFillPath(cg);
    CGContextRestoreGState(cg);
}
- (void)stroke
{
    CGContextRef cg = OpenCurrentCG(); if (!cg || [self isEmpty]) return;
    CGContextSaveGState(cg); [self _openLoadLineState:cg]; CGContextAddPath(cg, [self CGPath]); CGContextStrokePath(cg); CGContextRestoreGState(cg);
}
- (void)addClip
{
    CGContextRef cg = OpenCurrentCG(); if (!cg) return;
    CGContextSetFlatness(cg, [self flatness]); CGContextAddPath(cg, [self CGPath]);
    if ([self windingRule] == 1) CGContextEOClip(cg); else CGContextClip(cg);
}
+ (void)fillRect:(CGRect)r { NSRectFill(r); }
+ (void)strokeRect:(CGRect)r { NSBezierPath *p = [NSBezierPath bezierPathWithRect:r]; [p stroke]; }
+ (void)clipRect:(CGRect)r { NSRectClip(r); }
+ (void)strokeLineFromPoint:(CGPoint)a toPoint:(CGPoint)b { NSBezierPath *p = [NSBezierPath bezierPath]; [p moveToPoint:a]; [p lineToPoint:b]; [p stroke]; }
@end

@implementation NSView (OpenDisplayInContext)
/* the view and its subviews into the context: the origin of the view bounds is the origin of the rectangle that is drawn (the context keeps its own clip) */
- (void)displayRectIgnoringOpacity:(CGRect)rect inContext:(NSGraphicsContext *)ctx
{
    CGContextRef cg = [ctx CGContext]; if (!cg) return;
    CGRect fr = [self frame];
    CGContextSaveGState(cg);
    CGContextTranslateCTM(cg, -fr.origin.x, -fr.origin.y);
    OpenDrawViewTree(self, cg);
    CGContextRestoreGState(cg);
}
@end

@implementation NSColor (OpenDeviceColors)
/* device colours: the numbers go to the context as they are (this AppKit has no colour management, so these are the same values as sRGB ones) */
+ (NSColor *)colorWithDeviceRed:(CGFloat)r green:(CGFloat)g blue:(CGFloat)b alpha:(CGFloat)a { return [self colorWithSRGBRed:r green:g blue:b alpha:a]; }
+ (NSColor *)colorWithDeviceWhite:(CGFloat)w alpha:(CGFloat)a { return [self colorWithSRGBRed:w green:w blue:w alpha:a]; }
@end
