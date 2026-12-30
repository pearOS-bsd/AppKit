/* The Format menu of a text view: the actions the menu items send (NSFontManager's addFontTrait:/removeFontTrait:/modifyFont:, underline:, alignment),
 * and the attributes they leave in the text.  Build the same file against Apple's AppKit and against ours and compare the output. */
#import <Cocoa/Cocoa.h>

static void Show(NSString *step, NSTextView *v)
{
    NSTextStorage *ts = [v textStorage];
    printf("%s:", [step UTF8String]);
    for (NSUInteger i = 0; i < [ts length]; ) {
        NSRange r; NSDictionary *a = [ts attributesAtIndex:i longestEffectiveRange:&r inRange:NSMakeRange(0, [ts length])];
        NSFont *f = a[NSFontAttributeName]; NSParagraphStyle *p = a[NSParagraphStyleAttributeName];
        printf(" [%lu+%lu %s %g u=%ld al=%ld]", (unsigned long)r.location, (unsigned long)r.length, [[f fontName] UTF8String], [f pointSize], [a[NSUnderlineStyleAttributeName] longValue], p ? (long)[p alignment] : -1L);
        i = NSMaxRange(r);
    }
    printf("\n");
}

int main(void)
{
    @autoreleasepool {
        [NSApplication sharedApplication];
        NSWindow *w = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 300, 200) styleMask:NSWindowStyleMaskTitled backing:NSBackingStoreBuffered defer:YES];
        NSTextView *v = [[NSTextView alloc] initWithFrame:NSMakeRect(0, 0, 300, 200)];
        [[w contentView] addSubview:v];
        [v setRichText:YES];
        [v setString:@"hello world"];
        [v setFont:[NSFont fontWithName:@"Helvetica" size:12]];
        [w makeFirstResponder:v];
        NSFontManager *fm = [NSFontManager sharedFontManager];
        NSMenuItem *m = [[NSMenuItem alloc] initWithTitle:@"x" action:NULL keyEquivalent:@""];
        [fm setTarget:v];		/* no key window in a probe: the font action is sent to the text view */
        Show(@"start", v);
        [v setSelectedRange:NSMakeRange(0, 5)];
        [m setTag:NSBoldFontMask]; [m setAction:@selector(addFontTrait:)]; [m setTarget:fm];
        [v changeFont:fm];
        Show(@"changeFont with no action", v);
        [fm addFontTrait:m]; Show(@"bold", v);
        [m setTag:NSItalicFontMask]; [fm addFontTrait:m]; Show(@"italic", v);
        [fm removeFontTrait:m]; Show(@"remove italic", v);
        [m setTag:NSSizeUpFontAction]; [fm modifyFont:m]; Show(@"bigger", v);
        [m setTag:NSSizeDownFontAction]; [fm modifyFont:m]; Show(@"smaller", v);
        [v underline:nil]; Show(@"underline", v);
        [v underline:nil]; Show(@"underline again", v);
        [v alignCenter:nil]; Show(@"center", v);
        [v alignRight:nil]; Show(@"right", v);
        [v alignLeft:nil]; Show(@"left", v);
    }
    return 0;
}
