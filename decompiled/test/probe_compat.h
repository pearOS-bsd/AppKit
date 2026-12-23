/* the AppKit of the program: the Apple SDK when there is one, else our headers plus the declarations of the public calls that they leave out (pearOS builds without an SDK) */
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
#import "NSBitmapImageRep.h"
@interface NSView (ProbeDecl2)
- (BOOL)needsDisplay; - (void)setNeedsDisplayInRect:(NSRect)r; - (BOOL)needsToDrawRect:(NSRect)r; - (void)getRectsBeingDrawn:(const NSRect **)rects count:(NSInteger *)count;
- (void)displayIfNeeded; - (void)displayRect:(NSRect)r; - (void)displayIfNeededInRect:(NSRect)r; - (void)displayIfNeededIgnoringOpacity; - (BOOL)canDraw; - (BOOL)lockFocusIfCanDraw; - (void)lockFocus; - (void)unlockFocus;
- (NSBitmapImageRep *)bitmapImageRepForCachingDisplayInRect:(NSRect)r; - (void)cacheDisplayInRect:(NSRect)r toBitmapImageRep:(NSBitmapImageRep *)rep;
@end
@interface NSWindow (ProbeDecl2) - (BOOL)viewsNeedDisplay; - (BOOL)isVisible; - (void)orderBack:(id)s; - (void)close; - (void)setReleasedWhenClosed:(BOOL)b; @end
@interface NSBitmapImageRep (ProbeDecl2) - (NSInteger)pixelsWide; - (NSInteger)pixelsHigh; - (NSInteger)bitsPerPixel; - (NSInteger)samplesPerPixel; - (NSInteger)bitsPerSample; - (NSInteger)bytesPerRow; - (BOOL)hasAlpha; - (BOOL)isPlanar; - (unsigned char *)bitmapData; @end
enum { NSCompositingOperationSourceOver = 2 };
#endif
