/* NSStackView, NSSegmentedControl and NSMenuItemCell through their public API: defaults, state and frames.
 * Build the same file against Apple's AppKit and against ours and compare the lines. */
#import <Cocoa/Cocoa.h>

#define TRY(...) @try { __VA_ARGS__; } @catch (NSException *e) { printf("  EXCEPTION %s\n", [[e name] UTF8String]); fprintf(stderr, "why: %s\n", e.reason.UTF8String); } fflush(stdout)

static NSView *Box(CGFloat w, CGFloat h)
{
    NSView *v = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, w, h)];
    v.translatesAutoresizingMaskIntoConstraints = NO;
    [v.widthAnchor constraintEqualToConstant:w].active = YES;
    [v.heightAnchor constraintEqualToConstant:h].active = YES;
    return v;
}

static void Frames(const char *step, NSStackView *s)
{
    [s.superview layoutSubtreeIfNeeded];
    printf("%s: stack[%g %g %g %g]", step, s.frame.origin.x, s.frame.origin.y, s.frame.size.width, s.frame.size.height);
    for (NSView *v in s.arrangedSubviews) {
        NSRect f = v.frame;
        if (v.superview == s) printf(" [%g %g %g %g]", f.origin.x, f.origin.y, f.size.width, f.size.height);
        else printf(" [detached]");
    }
    printf("\n");
}

/* a stack pinned at the top left of a 600x400 view; width/height 0 leaves that axis to the content */
static NSStackView *Stack(NSView *top, CGFloat w, CGFloat h, NSArray *views)
{
    NSStackView *s = [NSStackView stackViewWithViews:views];
    s.translatesAutoresizingMaskIntoConstraints = NO;
    [top addSubview:s];
    [s.leadingAnchor constraintEqualToAnchor:top.leadingAnchor].active = YES;
    [s.topAnchor constraintEqualToAnchor:top.topAnchor].active = YES;
    if (w) [s.widthAnchor constraintEqualToConstant:w].active = YES;
    if (h) [s.heightAnchor constraintEqualToConstant:h].active = YES;
    return s;
}

static NSArray *Three(void) { return @[Box(40, 20), Box(60, 30), Box(20, 10)]; }

static void StackDefaults(void)
{
    NSStackView *s = [[NSStackView alloc] initWithFrame:NSMakeRect(0, 0, 200, 100)];
    printf("defaults: orientation %ld alignment %ld spacing %g distribution %ld detaches %d\n",
           (long)s.orientation, (long)s.alignment, s.spacing, (long)s.distribution, s.detachesHiddenViews);
    printf("priorities: hug %g %g clip %g %g insets %g %g %g %g translates %d\n",
           [s huggingPriorityForOrientation:0], [s huggingPriorityForOrientation:1],
           [s clippingResistancePriorityForOrientation:0], [s clippingResistancePriorityForOrientation:1],
           s.edgeInsets.top, s.edgeInsets.left, s.edgeInsets.bottom, s.edgeInsets.right, s.translatesAutoresizingMaskIntoConstraints);
    NSStackView *w = [NSStackView stackViewWithViews:Three()];
    printf("factory: orientation %ld alignment %ld spacing %g distribution %ld translates %d gravity %lu %lu %lu\n",
           (long)w.orientation, (long)w.alignment, w.spacing, (long)w.distribution, w.translatesAutoresizingMaskIntoConstraints,
           [w viewsInGravity:1].count, [w viewsInGravity:2].count, [w viewsInGravity:3].count);
    [w addArrangedSubview:Box(5, 5)];
    printf("added: gravity %lu %lu %lu arranged %lu views %lu\n", [w viewsInGravity:1].count, [w viewsInGravity:2].count,
           [w viewsInGravity:3].count, w.arrangedSubviews.count, w.views.count);
    w.orientation = 1;
    printf("vertical: alignment %ld\n", (long)w.alignment);
}

static void StackFrames(void)
{
    for (int o = 0; o < 2; o++)
        for (int d = -1; d <= 4; d++) {
            NSView *top = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 600, 400)];
            NSArray *views = @[Box(40, 20), Box(60, 30), Box(20, 10)];
            if (d >= 0 && d <= 2) {	/* the fill distributions resize their views: constraints that may give way, the second view's first */
                float p = 300;
                for (NSView *v in @[views[1], views[0], views[2]]) {
                    for (NSLayoutConstraint *c in v.constraints) if (o == 0 ? c.firstAttribute == NSLayoutAttributeWidth : c.firstAttribute == NSLayoutAttributeHeight) c.priority = p;
                    p += 100;
                }
            }
            NSStackView *s = Stack(top, o == 0 ? 300 : 0, o == 1 ? 200 : 0, views);
            s.orientation = o;
            s.distribution = d;
            char name[40]; snprintf(name, sizeof name, "o%d dist%d", o, d);
            TRY(Frames(name, s));
        }
    NSView *top = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 600, 400)];
    NSStackView *s = Stack(top, 0, 0, Three());
    TRY(Frames("hugging content", s));
    TRY(printf("fitting: %g %g\n", s.fittingSize.width, s.fittingSize.height));
    s.spacing = 20;
    TRY(Frames("spacing 20", s));
    s.edgeInsets = NSEdgeInsetsMake(1, 2, 3, 4);
    TRY(Frames("insets", s));
    s.alignment = NSLayoutAttributeTop;
    TRY(Frames("align top", s));
    s.alignment = NSLayoutAttributeBottom;
    TRY(Frames("align bottom", s));
    TRY([s setCustomSpacing:50 afterView:s.arrangedSubviews[0]]; Frames("custom 50", s));
    TRY(printf("custom: %g %g\n", [s customSpacingAfterView:s.arrangedSubviews[0]], [s customSpacingAfterView:s.arrangedSubviews[1]]));
    TRY([s.arrangedSubviews[1] setHidden:YES]; Frames("hidden", s); printf("detached %lu subviews %lu\n", s.detachedViews.count, s.subviews.count));
    TRY([s.arrangedSubviews[1] setHidden:NO]; Frames("shown", s));
    TRY([s insertArrangedSubview:Box(10, 10) atIndex:0]; Frames("insert 0", s));
    NSView *gone = s.arrangedSubviews[0];
    TRY([s removeArrangedSubview:gone]; printf("removed: arranged %lu superview %d\n", s.arrangedSubviews.count, gone.superview == s));
    TRY([gone removeFromSuperview]; Frames("after remove", s));
    TRY([s.arrangedSubviews[0] removeFromSuperview]; printf("removeFromSuperview: arranged %lu\n", s.arrangedSubviews.count));

    NSStackView *g = Stack(top, 300, 40, @[]);
    TRY([g addView:Box(40, 20) inGravity:1]; [g addView:Box(60, 30) inGravity:2]; [g addView:Box(20, 10) inGravity:3]; Frames("gravities", g));
    TRY([g addView:Box(10, 10) inGravity:1]; [g addView:Box(10, 10) inGravity:3]; Frames("gravities 5", g));
}

static void Segments(void)
{
    NSSegmentedControl *c = [[NSSegmentedControl alloc] initWithFrame:NSMakeRect(0, 0, 200, 24)];
    printf("seg defaults: count %ld selected %ld tracking %ld style %ld distribution %ld cell %s enabled %d\n",
           (long)c.segmentCount, (long)c.selectedSegment, (long)c.trackingMode, (long)c.segmentStyle,
           (long)c.segmentDistribution, [NSStringFromClass([c.cell class]) UTF8String], c.isEnabled);
    c.segmentCount = 3;
    printf("seg 3: selected %ld width %g label %s image %d enabled %d tag %ld scaling %ld\n", (long)c.selectedSegment, [c widthForSegment:0],
           [c labelForSegment:0].UTF8String ?: "(nil)", [c imageForSegment:0] != nil, [c isEnabledForSegment:0], (long)[c tagForSegment:0], (long)[c imageScalingForSegment:0]);
    [c setLabel:@"Day" forSegment:0]; [c setLabel:@"Week" forSegment:1]; [c setTag:7 forSegment:1]; [c setWidth:50 forSegment:2];
    NSSegmentedCell *cell = c.cell;
    printf("seg cell: count %ld label %s tag %ld width %g\n", (long)cell.segmentCount, [cell labelForSegment:1].UTF8String ?: "(nil)", (long)[cell tagForSegment:1], [cell widthForSegment:2]);
    c.selectedSegment = 1;
    printf("select 1: %ld %d %d %d tag %ld cellTag %ld\n", (long)c.selectedSegment, [c isSelectedForSegment:0], [c isSelectedForSegment:1], [c isSelectedForSegment:2], (long)c.selectedSegment, (long)cell.tag);
    [c setSelected:YES forSegment:2];
    printf("setSelected 2: %ld %d %d %d\n", (long)c.selectedSegment, [c isSelectedForSegment:0], [c isSelectedForSegment:1], [c isSelectedForSegment:2]);
    c.trackingMode = NSSegmentSwitchTrackingSelectAny;
    [c setSelected:YES forSegment:0];
    printf("any: %ld %d %d %d\n", (long)c.selectedSegment, [c isSelectedForSegment:0], [c isSelectedForSegment:1], [c isSelectedForSegment:2]);
    [c setSelected:NO forSegment:0];
    printf("any off 0: %ld\n", (long)c.selectedSegment);
    c.trackingMode = NSSegmentSwitchTrackingSelectOne;
    printf("one again: %ld %d %d %d\n", (long)c.selectedSegment, [c isSelectedForSegment:0], [c isSelectedForSegment:1], [c isSelectedForSegment:2]);
    TRY(c.selectedSegment = -1; printf("select -1: %ld %d %d %d\n", (long)c.selectedSegment, [c isSelectedForSegment:0], [c isSelectedForSegment:1], [c isSelectedForSegment:2]));
    TRY(c.selectedSegment = 9; printf("select 9: %ld\n", (long)c.selectedSegment));
    TRY(c.selectedSegment = 2; printf("selectSegmentWithTag 7: %d %ld\n", [c selectSegmentWithTag:7], (long)c.selectedSegment));
    TRY(printf("out of range label: %s\n", [c labelForSegment:5].UTF8String ?: "(nil)"));
    TRY([c setEnabled:NO forSegment:1]; printf("disabled: %d %d\n", [c isEnabledForSegment:0], [c isEnabledForSegment:1]));
    TRY(c.selectedSegment = 2; c.segmentCount = 2; printf("shrink: count %ld selected %ld label %s\n", (long)c.segmentCount, (long)c.selectedSegment, [c labelForSegment:1].UTF8String ?: "(nil)"));
    TRY(NSSegmentedControl *f = [NSSegmentedControl segmentedControlWithLabels:@[@"A", @"Bigger label"] trackingMode:NSSegmentSwitchTrackingSelectOne target:nil action:NULL];
        printf("factory: count %ld selected %ld tracking %ld width %g %g label %s translates %d\n", (long)f.segmentCount, (long)f.selectedSegment, (long)f.trackingMode,
               [f widthForSegment:0], [f widthForSegment:1], [f labelForSegment:1].UTF8String, f.translatesAutoresizingMaskIntoConstraints);
        printf("factory size: %g %g frame %g %g\n", f.intrinsicContentSize.width, f.intrinsicContentSize.height, f.frame.size.width, f.frame.size.height));
}

static void MenuCell(void)
{
    NSMenuItemCell *c = [[NSMenuItemCell alloc] init];
    printf("mic defaults: item %d sizing %d display %d tag %ld title '%s'\n", c.menuItem != nil, c.needsSizing, c.needsDisplay, (long)c.tag, c.title.UTF8String);
    NSMenuItem *i = [[NSMenuItem alloc] initWithTitle:@"Open Recent" action:NULL keyEquivalent:@"o"];
    i.tag = 5;
    c.menuItem = i;
    printf("mic item: item %d title '%s' tag %ld state %ld key '%s'\n", c.menuItem == i, c.title.UTF8String, (long)c.tag, (long)c.state, c.keyEquivalent.UTF8String);
    printf("mic widths: title %g image %g state %g key %g\n", c.titleWidth, c.imageWidth, c.stateImageWidth, c.keyEquivalentWidth);
    c.tag = 3;
    printf("mic tag: %ld item %ld\n", (long)c.tag, (long)i.tag);
    [c calcSize];
    printf("mic calcSize: sizing %d cellSize %g %g\n", c.needsSizing, c.cellSize.width, c.cellSize.height);
    printf("mic after calcSize: title %g image %g state %g key %g\n", c.titleWidth, c.imageWidth, c.stateImageWidth, c.keyEquivalentWidth);
    i.image = [[NSImage alloc] initWithSize:NSMakeSize(20, 12)];
    NSMenuItemCell *d = [[NSMenuItemCell alloc] init];
    d.menuItem = i;
    [d calcSize];
    printf("mic image: title %g image %g state %g key %g cellSize %g %g has %d\n", d.titleWidth, d.imageWidth, d.stateImageWidth, d.keyEquivalentWidth, d.cellSize.width, d.cellSize.height, d.image != nil);
    NSMenuItemCell *e = [[NSMenuItemCell alloc] init];
    e.menuItem = [NSMenuItem separatorItem];
    [e calcSize];
    printf("mic separator: title %g state %g cellSize %g %g\n", e.titleWidth, e.stateImageWidth, e.cellSize.width, e.cellSize.height);
}

int main(int argc, char **argv)
{
    @autoreleasepool {
        [NSApplication sharedApplication];
        setvbuf(stdout, NULL, _IONBF, 0);
        TRY(StackDefaults());
        TRY(StackFrames());
        if (argc > 1 && !strcmp(argv[1], "segments")) { TRY(Segments()); }	/* not implemented here yet */
        TRY(MenuCell());
        printf("done\n");
    }
    return 0;
}
