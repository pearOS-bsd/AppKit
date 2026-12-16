/* window_hello: the smallest application with a window of its own drawing: a titled window, a view that draws shapes, a menu-less run loop.  Same source on the Mac (Apple's AppKit) and
 * on pearOS (this AppKit, into the window server): run it, take a screenshot of the screen and look at the window. */
#import "probe_compat.h"

@interface HelloView : NSView @end
@implementation HelloView
- (void)drawRect:(NSRect)dirty
{
    NSRect b = self.bounds;
    [[NSColor colorWithDeviceRed:0.12 green:0.16 blue:0.24 alpha:1] set]; NSRectFill(b);
    NSBezierPath *o = [NSBezierPath bezierPathWithOvalInRect:NSMakeRect(20, 20, 120, 120)];
    [[NSColor colorWithDeviceRed:0.2 green:0.7 blue:0.35 alpha:1] setFill]; [o fill];
    [[NSColor colorWithDeviceRed:1 green:1 blue:1 alpha:1] setStroke]; [o setLineWidth:4]; [o stroke];
    [[NSColor colorWithDeviceRed:0.95 green:0.55 blue:0.1 alpha:1] set]; NSRectFill(NSMakeRect(170, 30, 100, 40));
    [[NSColor colorWithDeviceRed:0.9 green:0.9 blue:0.2 alpha:0.6] set]; NSFrameRectWithWidth(NSMakeRect(160, 20, 130, 130), 5);
    NSBezierPath *l = [NSBezierPath bezierPath]; [l moveToPoint:NSMakePoint(170, 100)]; [l lineToPoint:NSMakePoint(230, 140)]; [l lineToPoint:NSMakePoint(280, 90)];
    [l setLineWidth:6]; [l setLineCapStyle:NSLineCapStyleRound]; [l setLineJoinStyle:NSLineJoinStyleRound]; [[NSColor colorWithDeviceRed:0.4 green:0.6 blue:1 alpha:1] setStroke]; [l stroke];
}
@end

@interface HelloDelegate : NSObject @property (strong) NSWindow *window; @end
@implementation HelloDelegate
- (void)applicationDidFinishLaunching:(NSNotification *)n
{
    self.window = [[NSWindow alloc] initWithContentRect:NSMakeRect(200, 200, 320, 180) styleMask:(NSWindowStyleMaskTitled | NSWindowStyleMaskClosable) backing:NSBackingStoreBuffered defer:NO];
    [self.window setTitle:@"window_hello"];
    [self.window setContentView:[[HelloView alloc] initWithFrame:NSMakeRect(0, 0, 320, 180)]];
    [self.window makeKeyAndOrderFront:nil];
    fprintf(stderr, "window_hello: window is up\n");
}
@end

int main(void)
{
    @autoreleasepool {
        NSApplication *app = [NSApplication sharedApplication];
        HelloDelegate *d = [HelloDelegate new]; [app setDelegate:(id)d];
        [app run];
    }
    return 0;
}
