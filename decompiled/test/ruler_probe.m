// Rulers of a text view in a scroll view. Run on macOS against Apple's AppKit and against ours: the output must agree.
#import <Cocoa/Cocoa.h>

static void Say(NSString *tag, NSScrollView *s, NSTextView *t)
{
    NSRulerView *h = s.horizontalRulerView;
    NSRect c = s.contentView.frame;
    printf("%s visible %d/%d has %d/%d clip %g %g %g %g\n", tag.UTF8String, s.rulersVisible, t.isRulerVisible, s.hasHorizontalRuler, s.hasVerticalRuler,
           c.origin.x, c.origin.y, c.size.width, c.size.height);
    if (!h || !s.rulersVisible) return;
    printf("%s ruler %g %g flipped %d orientation %ld thickness %g %g/%g/%g required %g origin %g units %s client %d\n", tag.UTF8String,
           h.frame.size.width, h.frame.size.height, h.isFlipped, (long)h.orientation, h.ruleThickness, h.reservedThicknessForMarkers,
           h.reservedThicknessForAccessoryView, h.baselineLocation, h.requiredThickness, h.originOffset, h.measurementUnits.UTF8String, h.clientView == t);
    for (NSRulerMarker *m in h.markers)
        printf("%s marker %g %g %d\n", tag.UTF8String, m.markerLocation, m.imageOrigin.x, m.isMovable);
}

int main(void)
{
    @autoreleasepool {
        [NSApplication sharedApplication];
        setvbuf(stdout, NULL, _IONBF, 0);
        [[NSUserDefaults standardUserDefaults] setObject:@"Centimeters" forKey:@"AppleMeasurementUnits"];
        NSScrollView *s = [[NSScrollView alloc] initWithFrame:NSMakeRect(0, 0, 500, 300)];
        NSTextView *t = [[NSTextView alloc] initWithFrame:NSMakeRect(0, 0, 500, 300)];
        t.richText = YES;
        t.usesRuler = YES;
        t.string = @"one\ttwo";
        s.documentView = t;
        NSWindow *w = [[NSWindow alloc] initWithContentRect:NSMakeRect(100, 100, 500, 300) styleMask:NSWindowStyleMaskTitled backing:NSBackingStoreBuffered defer:NO];
        w.contentView = s;
        [w makeFirstResponder:t];
        printf("rulerViewClass %s\n", [NSStringFromClass([NSScrollView rulerViewClass]) UTF8String]);
        Say(@"first", s, t);
        [t toggleRuler:nil];
        [w layoutIfNeeded];
        Say(@"shown", s, t);
        NSMutableParagraphStyle *p = [[NSMutableParagraphStyle alloc] init];
        p.headIndent = 36;
        p.firstLineHeadIndent = 18;
        p.tailIndent = 300;
        p.tabStops = @[ [[NSTextTab alloc] initWithTextAlignment:NSTextAlignmentLeft location:100 options:@{}],
                        [[NSTextTab alloc] initWithTextAlignment:NSTextAlignmentRight location:200 options:@{}] ];
        [t.textStorage addAttribute:NSParagraphStyleAttributeName value:p range:NSMakeRange(0, t.string.length)];
        t.selectedRange = NSMakeRange(1, 0);
        [t updateRuler];
        Say(@"styled", s, t);
        [t toggleRuler:nil];
        [w layoutIfNeeded];
        Say(@"hidden", s, t);
    }
    return 0;
}
