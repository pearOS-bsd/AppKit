/* Auto Layout: constraints made in code, with anchors and with the visual format, priorities, intrinsic sizes and a resize.
 * Build the same file against Apple's AppKit and against ours and compare the frames. */
#import <Cocoa/Cocoa.h>

@interface Sized : NSView @end
@implementation Sized
- (NSSize)intrinsicContentSize { return NSMakeSize(70, 22); }
@end

static NSView *Add(NSView *parent, Class k)
{
    NSView *v = [[k alloc] initWithFrame:NSZeroRect];
    [v setTranslatesAutoresizingMaskIntoConstraints:NO];
    [parent addSubview:v];
    return v;
}

static void Show(NSString *step, NSArray *views)
{
    printf("%s:", [step UTF8String]);
    for (NSView *v in views) { NSRect f = [v frame]; printf(" [%g %g %g %g]", f.origin.x, f.origin.y, f.size.width, f.size.height); }
    printf("\n");
    fflush(stdout);
}

int main(void)
{
    @autoreleasepool {
        [NSApplication sharedApplication];
        NSView *top = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 400, 300)];
        NSView *a = Add(top, [NSView class]), *b = Add(top, [NSView class]), *c = Add(top, [Sized class]), *d = Add(a, [NSView class]);
        NSArray *all = @[top, a, b, c, d];

        [NSLayoutConstraint activateConstraints:@[
            [a.leadingAnchor constraintEqualToAnchor:top.leadingAnchor constant:20],
            [a.topAnchor constraintEqualToAnchor:top.topAnchor constant:20],
            [a.widthAnchor constraintEqualToConstant:100],
            [a.heightAnchor constraintEqualToConstant:50] ]];
        [top addConstraints:@[
            [NSLayoutConstraint constraintWithItem:b attribute:NSLayoutAttributeLeading relatedBy:NSLayoutRelationEqual toItem:a attribute:NSLayoutAttributeTrailing multiplier:1 constant:8],
            [NSLayoutConstraint constraintWithItem:b attribute:NSLayoutAttributeTrailing relatedBy:NSLayoutRelationEqual toItem:top attribute:NSLayoutAttributeTrailing multiplier:1 constant:-20],
            [NSLayoutConstraint constraintWithItem:b attribute:NSLayoutAttributeTop relatedBy:NSLayoutRelationEqual toItem:a attribute:NSLayoutAttributeTop multiplier:1 constant:0],
            [NSLayoutConstraint constraintWithItem:b attribute:NSLayoutAttributeHeight relatedBy:NSLayoutRelationEqual toItem:a attribute:NSLayoutAttributeHeight multiplier:2 constant:0] ]];
        [top addConstraints:[NSLayoutConstraint constraintsWithVisualFormat:@"H:|-10-[c]" options:0 metrics:nil views:NSDictionaryOfVariableBindings(c)]];
        [top addConstraints:[NSLayoutConstraint constraintsWithVisualFormat:@"V:[c]-12-|" options:0 metrics:nil views:NSDictionaryOfVariableBindings(c)]];
        [d.centerXAnchor constraintEqualToAnchor:a.centerXAnchor].active = YES;
        [d.centerYAnchor constraintEqualToAnchor:a.centerYAnchor].active = YES;
        NSLayoutConstraint *w = [d.widthAnchor constraintEqualToConstant:90];
        w.priority = 500; w.active = YES;
        [d.widthAnchor constraintLessThanOrEqualToConstant:60].active = YES;
        [d.heightAnchor constraintEqualToAnchor:a.heightAnchor multiplier:0.5].active = YES;

        [top layoutSubtreeIfNeeded];
        Show(@"first", all);
        [top setFrameSize:NSMakeSize(600, 400)];
        [top layoutSubtreeIfNeeded];
        Show(@"resized", all);
        w.constant = 30;
        [top layoutSubtreeIfNeeded];
        Show(@"constant changed", all);
        printf("fitting %g %g\n", [top fittingSize].width, [top fittingSize].height);

        /* the content sizes of the controls */
        for (NSString *t in @[@"Hi", @"Smart copy/paste", @"Check spelling as you type"]) {
            NSTextField *l = [NSTextField labelWithString:t];
            NSButton *k = [NSButton checkboxWithTitle:t target:nil action:NULL], *r = [NSButton radioButtonWithTitle:t target:nil action:NULL];
            printf("sizes %s: label %g %g check %g %g radio %g %g\n", t.UTF8String, l.intrinsicContentSize.width, l.intrinsicContentSize.height,
                   k.intrinsicContentSize.width, k.intrinsicContentSize.height, r.intrinsicContentSize.width, r.intrinsicContentSize.height);
        }

        /* sizes, baselines and insets by control size, and a label next to a field on one baseline */
        for (NSNumber *z in @[@9, @11, @13]) {
            NSFont *f = [NSFont systemFontOfSize:z.doubleValue];
            NSTextField *l = [NSTextField labelWithString:@"Text"], *ed = [NSTextField textFieldWithString:@"Text"];
            l.font = f; ed.font = f;
            printf("%g: label %g %g first %g last %g inset %g field h %g first %g last %g\n", z.doubleValue, l.intrinsicContentSize.width, l.intrinsicContentSize.height, l.firstBaselineOffsetFromTop, l.lastBaselineOffsetFromBottom, l.alignmentRectInsets.left,
                   ed.intrinsicContentSize.height, ed.firstBaselineOffsetFromTop, ed.lastBaselineOffsetFromBottom);
            NSView *row = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 300, 60)];
            [l setTranslatesAutoresizingMaskIntoConstraints:NO]; [ed setTranslatesAutoresizingMaskIntoConstraints:NO];
            [row addSubview:l]; [row addSubview:ed];
            [NSLayoutConstraint activateConstraints:@[
                [l.leadingAnchor constraintEqualToAnchor:row.leadingAnchor constant:20], [l.topAnchor constraintEqualToAnchor:row.topAnchor constant:20],
                [ed.leadingAnchor constraintEqualToAnchor:l.trailingAnchor constant:8], [ed.trailingAnchor constraintEqualToAnchor:row.trailingAnchor constant:-20],
                [ed.firstBaselineAnchor constraintEqualToAnchor:l.firstBaselineAnchor] ]];
            [row layoutSubtreeIfNeeded];
            Show(@"row", @[l, ed]);
        }

        /* a view that keeps its autoresizing mask next to constrained ones */
        NSView *m = [[NSView alloc] initWithFrame:NSMakeRect(5, 5, 40, 40)];
        m.autoresizingMask = NSViewWidthSizable;
        [top addSubview:m];
        NSView *e = Add(top, [NSView class]);
        [e.leadingAnchor constraintEqualToAnchor:m.trailingAnchor constant:4].active = YES;
        [e.bottomAnchor constraintEqualToAnchor:m.bottomAnchor].active = YES;
        [e.widthAnchor constraintEqualToConstant:10].active = YES;
        [e.heightAnchor constraintEqualToConstant:10].active = YES;
        [top layoutSubtreeIfNeeded];
        Show(@"with a mask", @[m, e]);
        [top setFrameSize:NSMakeSize(500, 400)];
        [top layoutSubtreeIfNeeded];
        Show(@"mask resized", @[m, e]);
    }
    return 0;
}
