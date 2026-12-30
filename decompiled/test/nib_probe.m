/* nib_probe.m — loads a compiled nib and prints what the controls show, to compare this AppKit with Apple's line by line.
 *   nib_probe DIR NAME      DIR holds NAME.nib (a test copy of an application's nib; never in a repository)
 * The user defaults set below are read back by the bindings of the nib (TextEdit's Preferences.nib: values.ShowRuler and others). */
#import <Cocoa/Cocoa.h>

@interface Owner : NSObject { NSMutableDictionary *_v; }
@end
@implementation Owner
- (instancetype)init { if ((self = [super init])) _v = [NSMutableDictionary new]; return self; }
- (id)valueForUndefinedKey:(NSString *)k { return _v[k]; }
- (void)setValue:(id)x forUndefinedKey:(NSString *)k { if (x) _v[k] = x; else [_v removeObjectForKey:k]; }
@end

static void Line(int d, NSString *s) { printf("%*s%s\n", d * 2, "", [s UTF8String]); }

static const char *Kind(id v)
{
    for (NSString *n in @[@"NSPopUpButton", @"NSButton", @"NSTextField", @"NSMatrix", @"NSTabView", @"NSBox", @"NSScrollView", @"NSView"])
        if ([v isKindOfClass:NSClassFromString(n)]) return [n UTF8String];
    return "other";
}

static int frames;		/* third argument "frames": the laid out frame of every view */
static NSString *Item(id v)
{
    if (!v) return @"-";
    NSString *t = [v isKindOfClass:[NSButton class]] && ![v isKindOfClass:[NSPopUpButton class]] ? [(NSButton *)v title] : [v respondsToSelector:@selector(stringValue)] && ![v isKindOfClass:[NSPopUpButton class]] && ![v isKindOfClass:[NSMatrix class]] ? [v stringValue] : @"";
    if (![v isKindOfClass:[NSView class]]) return NSStringFromClass([v class]);
    return [NSString stringWithFormat:@"%s'%@'", Kind(v), t.length > 16 ? [t substringToIndex:16] : t];
}
static void Walk(NSView *v, int d)
{
    if (frames) for (NSLayoutConstraint *c in [v constraints]) if (![NSStringFromClass([c class]) isEqualToString:@"NSContentSizeLayoutConstraint"])
        printf("C %s.%ld %ld %s.%ld %g @%g\n", Item(c.firstItem).UTF8String, (long)c.firstAttribute, (long)c.relation, Item(c.secondItem).UTF8String, (long)c.secondAttribute, c.constant, (double)c.priority);
    if (frames) { NSRect f = [v frame]; NSString *t = [v respondsToSelector:@selector(stringValue)] ? [(id)v stringValue] : @""; if ([v isKindOfClass:[NSButton class]] && ![v isKindOfClass:[NSPopUpButton class]]) t = [(NSButton *)v title];
        Line(d, [NSString stringWithFormat:@"F %s '%@' %g %g %g %g", Kind(v), t.length > 24 ? [t substringToIndex:24] : t, f.origin.x, f.origin.y, f.size.width, f.size.height]); }
    NSString *k = @(Kind(v)), *h = [NSString stringWithFormat:@"%@%@", [v isHidden] ? @" hidden" : @"", [v translatesAutoresizingMaskIntoConstraints] ? @"" : @" autolayout"];
    if ([k isEqualToString:@"NSPopUpButton"]) {
        NSPopUpButton *p = (NSPopUpButton *)v;
        Line(d, [NSString stringWithFormat:@"popup sel=%ld tag=%ld '%@' enabled=%d%@ items=[%@]", (long)[p indexOfSelectedItem], (long)[p selectedTag], [p titleOfSelectedItem], [p isEnabled], h, [[p itemTitles] componentsJoinedByString:@"|"]]);
        return;
    }
    if ([k isEqualToString:@"NSButton"]) {
        NSButton *b = (NSButton *)v;
        Line(d, [NSString stringWithFormat:@"button '%@' state=%ld enabled=%d tag=%ld key=%@%@", [b title], (long)[b state], [b isEnabled], (long)[b tag], [[b keyEquivalent] isEqualToString:@"\r"] ? @"return" : [b keyEquivalent], h]);
        return;
    }
    if ([k isEqualToString:@"NSTextField"]) {
        NSTextField *t = (NSTextField *)v;
        Line(d, [NSString stringWithFormat:@"field '%@' enabled=%d editable=%d selectable=%d bezeled=%d bordered=%d align=%ld size=%g%@", [t stringValue], [t isEnabled], [t isEditable], [t isSelectable], [t isBezeled], [t isBordered], (long)[t alignment], [[t font] pointSize], h]);
        return;
    }
    if ([k isEqualToString:@"NSMatrix"]) {
        NSMatrix *m = (NSMatrix *)v;
        Line(d, [NSString stringWithFormat:@"matrix %ldx%ld selectedTag=%ld%@", (long)[m numberOfRows], (long)[m numberOfColumns], (long)[[m selectedCell] tag], h]);
        for (NSButtonCell *c in [m cells]) Line(d + 1, [NSString stringWithFormat:@"cell '%@' state=%ld tag=%ld", [c title], (long)[c state], (long)[c tag]]);
        return;
    }
    if ([k isEqualToString:@"NSTabView"]) {
        NSTabView *t = (NSTabView *)v;
        Line(d, [NSString stringWithFormat:@"tabview selected=%ld%@", (long)[t indexOfTabViewItem:[t selectedTabViewItem]], h]);
        for (NSTabViewItem *it in [t tabViewItems]) { Line(d + 1, [NSString stringWithFormat:@"tab '%@'", [it label]]); Walk([it view], d + 2); }
        return;
    }
    Line(d, [NSString stringWithFormat:@"%@%@", k, h]);
    for (NSView *s in [v subviews]) Walk(s, d + 1);
}

/* the transformer TextEdit registers itself */
@interface FontNameTransformer : NSValueTransformer
@end
@implementation FontNameTransformer
- (id)transformedValue:(id)v { return @"font"; }
@end

int main(int argc, char **argv)
{
    @autoreleasepool {
        if (argc < 3) { fprintf(stderr, "usage: nib_probe DIR NAME\n"); return 2; }
        [NSApplication sharedApplication];
        [NSValueTransformer setValueTransformer:[FontNameTransformer new] forName:@"FontNameTransformer"];
        NSUserDefaults *u = [NSUserDefaults standardUserDefaults];
        [u removePersistentDomainForName:[[NSProcessInfo processInfo] processName]];
        NSDictionary *set = @{ @"ShowRuler": @NO, @"SmartQuotes": @YES, @"SmartDashes": @NO, @"WidthInChars": @91, @"HeightInChars": @33, @"author": @"Probe Author", @"RichText": @0, @"ShowPageBreaks": @YES, @"IgnoreHTML": @YES };
        for (NSString *k in set) [u setObject:set[k] forKey:k];
        Owner *o = [Owner new];
        NSArray *top = nil;
        BOOL ok = [[NSBundle bundleWithPath:@(argv[1])] loadNibNamed:@(argv[2]) owner:o topLevelObjects:&top];
        printf("loaded %d\n", ok);
        for (id x in top) {
            if (argc > 3) { frames = 1; if ([x isKindOfClass:[NSWindow class]]) [[x contentView] layoutSubtreeIfNeeded]; }
            if ([x isKindOfClass:[NSWindow class]]) { printf("window '%s'\n", [[x title] UTF8String]); Walk([x contentView], 1); }
            else if ([x isKindOfClass:[NSView class]]) { printf("view\n"); Walk(x, 1); }
        }
        /* model -> view after the load */
        [[[NSUserDefaultsController sharedUserDefaultsController] values] setValue:@NO forKey:@"SmartQuotes"];
        [u setObject:@"Changed" forKey:@"author"];
        [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.5]];
        printf("after change\n");
        for (id x in top) if ([x isKindOfClass:[NSWindow class]]) Walk([x contentView], 1);
        [u removePersistentDomainForName:[[NSProcessInfo processInfo] processName]];
    }
    return 0;
}
