/* Small behaviours of NSControl, NSClipView, NSView, NSMenu, NSScrollView, NSDocument and NSTextView keyboard selection.
 * Build the same file against Apple's AppKit and against ours and compare the lines. */
#import <Cocoa/Cocoa.h>

#define TRY(...) @try { __VA_ARGS__; } @catch (NSException *e) { printf("  EXCEPTION %s\n", [[e name] UTF8String]); fprintf(stderr, "why: %s\n", e.reason.UTF8String); } fflush(stdout)

@interface Flipped : NSView @end
@implementation Flipped
- (BOOL)isFlipped { return YES; }
@end

@interface WrapperDoc : NSDocument @end
@implementation WrapperDoc
- (BOOL)readFromFileWrapper:(NSFileWrapper *)w ofType:(NSString *)t error:(NSError **)e
{ printf("read wrapper: regular %d bytes %lu\n", w.isRegularFile, w.regularFileContents.length); return YES; }
@end
@interface DataDoc : NSDocument @end
@implementation DataDoc
- (BOOL)readFromData:(NSData *)d ofType:(NSString *)t error:(NSError **)e { printf("read data: bytes %lu\n", d.length); return YES; }
@end

static void Key(NSTextView *t, unsigned short code, unichar ch, NSEventModifierFlags mods)
{
    NSString *s = [NSString stringWithCharacters:&ch length:1];
    NSEvent *e = [NSEvent keyEventWithType:NSEventTypeKeyDown location:NSZeroPoint modifierFlags:mods timestamp:0
        windowNumber:[t.window respondsToSelector:@selector(windowNumber)] ? t.window.windowNumber : 0 context:nil characters:s charactersIgnoringModifiers:s isARepeat:NO keyCode:code];
    [t keyDown:e];
}

int main(void)
{
    @autoreleasepool {
        [NSApplication sharedApplication];
        TRY(NSButton *b = [[NSButton alloc] init]; NSImageView *i = [[NSImageView alloc] init];
            printf("plain init: button cell %d image view cell %d button new %d\n", b.cell != nil, i.cell != nil, [NSButton new].cell != nil));
        TRY(NSClipView *c = [[NSClipView alloc] initWithFrame:NSMakeRect(0, 0, 100, 100)];
            printf("clip flipped: empty %d", c.isFlipped);
            c.documentView = [[Flipped alloc] initWithFrame:NSMakeRect(0, 0, 50, 300)];
            printf(" flipped doc %d", c.isFlipped);
            c.documentView = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 50, 300)];
            printf(" plain doc %d\n", c.isFlipped));
        TRY(NSView *p = [[NSView alloc] init]; NSView *a = [[NSView alloc] init], *b = [[NSView alloc] init], *c = [[NSView alloc] init], *d = [[NSView alloc] init];
            [p addSubview:a]; [p addSubview:b positioned:NSWindowBelow relativeTo:nil]; [p addSubview:c positioned:NSWindowAbove relativeTo:nil];
            [p addSubview:d positioned:NSWindowBelow relativeTo:a];
            printf("positioned: a %lu b %lu c %lu d %lu\n", [p.subviews indexOfObject:a], [p.subviews indexOfObject:b], [p.subviews indexOfObject:c], [p.subviews indexOfObject:d]);
            [p addSubview:b positioned:NSWindowAbove relativeTo:c];
            printf("moved: a %lu b %lu c %lu d %lu count %lu\n", [p.subviews indexOfObject:a], [p.subviews indexOfObject:b], [p.subviews indexOfObject:c], [p.subviews indexOfObject:d], p.subviews.count));
        TRY(NSMenu *m = [[NSMenu alloc] initWithTitle:@"M"]; printf("menu: autoenables %d", m.autoenablesItems); m.autoenablesItems = NO;
            [m addItemWithTitle:@"a" action:NULL keyEquivalent:@""]; [m removeAllItems]; printf(" off %d items %ld delegate %d\n", m.autoenablesItems, (long)m.numberOfItems, m.delegate != nil));
        TRY(NSScrollView *s = [[NSScrollView alloc] initWithFrame:NSMakeRect(0, 0, 100, 100)];
            printf("scroll: draws %d", s.drawsBackground); s.drawsBackground = NO; printf(" off %d\n", s.drawsBackground));
        TRY(NSView *v = [[NSView alloc] init]; printf("view: label %d types %lu", v.accessibilityLabel != nil, v.registeredDraggedTypes.count);
            v.accessibilityLabel = @"x"; [v registerForDraggedTypes:@[NSPasteboardTypeString, NSPasteboardTypeString]];
            printf(" set '%s' types %lu", v.accessibilityLabel.UTF8String, v.registeredDraggedTypes.count);
            [v unregisterDraggedTypes]; printf(" unreg %lu\n", v.registeredDraggedTypes.count));
        TRY(NSWindow *w = [[NSWindow alloc] initWithContentRect:NSMakeRect(10, 10, 200, 100) styleMask:NSWindowStyleMaskTitled backing:NSBackingStoreBuffered defer:NO screen:[NSScreen mainScreen]];
            printf("window screen init: content %g %g\n", w.contentView.frame.size.width, w.contentView.frame.size.height));
        TRY(NSViewController *vc = [[NSViewController alloc] init]; vc.view = [[NSView alloc] init];
            NSSplitViewItem *s = [NSSplitViewItem sidebarWithViewController:vc];
            printf("sidebar item: behavior %ld canCollapse %d collapsed %d\n", (long)s.behavior, s.canCollapse, s.isCollapsed));
        TRY(NSString *path = [NSTemporaryDirectory() stringByAppendingPathComponent:@"fixes_probe.txt"];
            [@"hello" writeToFile:path atomically:NO encoding:NSUTF8StringEncoding error:NULL];
            NSURL *u = [NSURL fileURLWithPath:path]; NSError *e = nil;
            printf("wrapper doc: %d\n", [[[WrapperDoc alloc] init] readFromURL:u ofType:@"public.plain-text" error:&e]);
            printf("data doc: %d\n", [[[DataDoc alloc] init] readFromURL:u ofType:@"public.plain-text" error:&e]));
        TRY(NSWindow *w = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 300, 100) styleMask:NSWindowStyleMaskTitled backing:NSBackingStoreBuffered defer:NO];
            NSTextView *t = [[NSTextView alloc] initWithFrame:NSMakeRect(0, 0, 300, 100)]; [w.contentView addSubview:t]; [w makeFirstResponder:t];
            t.string = @"ab\U0001F600cd";
#define SEL_(step) printf(step ": %lu %lu\n", t.selectedRange.location, t.selectedRange.length)
            t.selectedRange = NSMakeRange(2, 0); SEL_("caret");
            Key(t, 124, NSRightArrowFunctionKey, 0); SEL_("right over emoji");
            Key(t, 123, NSLeftArrowFunctionKey, 0); SEL_("left over emoji");
            Key(t, 124, NSRightArrowFunctionKey, NSEventModifierFlagShift); SEL_("shift right");
            Key(t, 124, NSRightArrowFunctionKey, NSEventModifierFlagShift); SEL_("shift right");
            Key(t, 123, NSLeftArrowFunctionKey, NSEventModifierFlagShift); SEL_("shift left");
            Key(t, 123, NSLeftArrowFunctionKey, 0); SEL_("collapse left");
            Key(t, 123, NSLeftArrowFunctionKey, NSEventModifierFlagShift); SEL_("shift left");
            Key(t, 123, NSLeftArrowFunctionKey, NSEventModifierFlagShift); SEL_("shift left");
            Key(t, 124, NSRightArrowFunctionKey, 0); SEL_("collapse right"));
        printf("done\n");
    }
    return 0;
}
