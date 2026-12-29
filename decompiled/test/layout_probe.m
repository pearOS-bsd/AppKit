// layout_probe.m - what a document window (TextEdit) asks of AppKit when it is built and resized:
// autoresizing, the content size of a scroll view, rulers, menu look-ups.  Prints lines to compare with Apple's.
#import <Cocoa/Cocoa.h>

static void rect(const char *what, NSRect r)
{
    printf("%s %g %g %g %g\n", what, r.origin.x, r.origin.y, r.size.width, r.size.height);
}

static void autoresize(void)
{
    for (unsigned mask = 0; mask < 64; mask++) {
        NSView *p = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 200, 100)];
        NSView *c = [[NSView alloc] initWithFrame:NSMakeRect(10, 20, 100, 50)];
        c.autoresizingMask = mask;
        [p addSubview:c];
        [p setFrameSize:NSMakeSize(301, 143)];
        printf("mask %u/%lu ", mask, (unsigned long)c.autoresizingMask);
        rect("grown", c.frame);
        [p setFrame:NSMakeRect(5, 5, 150, 80)];
        printf("mask %u ", mask);
        rect("shrunk", c.frame);
    }
    NSView *p = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 200, 100)];
    NSView *c = [[NSView alloc] initWithFrame:NSMakeRect(10, 20, 100, 50)];
    c.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
    [p addSubview:c];
    p.autoresizesSubviews = NO;
    [p setFrameSize:NSMakeSize(300, 200)];
    rect("not autoresizing", c.frame);
}

static void scroll(void)
{
    for (int border = 0; border < 4; border++)
        for (int bars = 0; bars < 4; bars++) {
            NSScrollView *s = [[NSScrollView alloc] initWithFrame:NSMakeRect(0, 0, 200, 100)];
            s.scrollerStyle = NSScrollerStyleOverlay;
            s.borderType = border;
            s.hasVerticalScroller = bars & 1;
            s.hasHorizontalScroller = bars >> 1;
            NSSize z = s.contentSize;
            printf("border %d bars %d content %g %g\n", border, bars, z.width, z.height);
        }
    NSScrollView *s = [[NSScrollView alloc] initWithFrame:NSMakeRect(0, 0, 200, 100)];
    printf("rulers %d %d scroller %d\n", s.hasVerticalRuler, s.hasHorizontalRuler, s.verticalScroller != nil);
    s.hasVerticalRuler = YES;
    s.hasHorizontalRuler = YES;
    printf("rulers %d %d\n", s.hasVerticalRuler, s.hasHorizontalRuler);
}

@interface Target : NSObject
- (void)one:(id)sender;
- (void)two:(id)sender;
@end
@implementation Target
- (void)one:(id)sender {}
- (void)two:(id)sender {}
@end

static void menu(void)
{
    Target *t = [Target new], *u = [Target new];
    NSMenu *m = [[NSMenu alloc] initWithTitle:@"m"];
    [m addItemWithTitle:@"a" action:@selector(one:) keyEquivalent:@""].target = t;
    [m addItemWithTitle:@"b" action:@selector(two:) keyEquivalent:@""].target = t;
    [m addItemWithTitle:@"c" action:@selector(one:) keyEquivalent:@""].target = u;
    printf("index %ld %ld %ld %ld %ld %ld\n",
        (long)[m indexOfItemWithTarget:t andAction:@selector(one:)], (long)[m indexOfItemWithTarget:t andAction:@selector(two:)],
        (long)[m indexOfItemWithTarget:u andAction:@selector(one:)], (long)[m indexOfItemWithTarget:u andAction:@selector(two:)],
        (long)[m indexOfItemWithTarget:u andAction:NULL], (long)[m indexOfItemWithTarget:nil andAction:@selector(one:)]);
    NSMenuItem *i = [m itemAtIndex:0];
    printf("section %d enabled %d", i.isSectionHeader, i.enabled);
    i.identifier = @"x";
    printf(" identifier %s\n", i.identifier.UTF8String);
}

static void textview(void)
{
    NSTextView *t = [[NSTextView alloc] initWithFrame:NSMakeRect(0, 0, 200, 100)];
    printf("min %g %g max %g\n", t.minSize.width, t.minSize.height, t.maxSize.width);
    t.minSize = NSMakeSize(10, 20);
    t.maxSize = NSMakeSize(1000, 2000);
    printf("min %g %g max %g %g\n", t.minSize.width, t.minSize.height, t.maxSize.width, t.maxSize.height);
    printf("identifier %s mask %lu\n", t.identifier ? t.identifier.UTF8String : "nil", (unsigned long)t.autoresizingMask);
    t.identifier = @"first";
    printf("identifier %s\n", t.identifier.UTF8String);
}

int main(void)
{
    @autoreleasepool {
        setvbuf(stdout, NULL, _IONBF, 0);
        [NSApplication sharedApplication];
        autoresize();
        scroll();
        menu();
        textview();
    }
    return 0;
}
