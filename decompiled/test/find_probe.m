/* The text finder of a text view as the Find menu drives it (-performTextFinderAction:): the find pasteboard, next and previous
 * with wrap around, "use selection for find", and the find bar of the scroll view.  Build against Apple's AppKit and against ours. */
#import <Cocoa/Cocoa.h>

static void Do(NSTextView *v, NSScrollView *s, NSInteger tag, NSString *step)
{
    NSMenuItem *m = [[NSMenuItem alloc] initWithTitle:@"x" action:@selector(performTextFinderAction:) keyEquivalent:@""];
    m.tag = tag;
    [v performTextFinderAction:m];
    printf("%s: sel %lu+%lu bar %d\n", step.UTF8String, (unsigned long)v.selectedRange.location, (unsigned long)v.selectedRange.length, s.isFindBarVisible);
}

int main(void)
{
    @autoreleasepool {
        [NSApplication sharedApplication];
        NSPasteboard *pb = [NSPasteboard pasteboardWithName:NSPasteboardNameFind];
        NSString *old = [pb stringForType:NSPasteboardTypeString];
        NSWindow *w = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 400, 300) styleMask:NSWindowStyleMaskTitled backing:NSBackingStoreBuffered defer:YES];
        NSScrollView *s = [[NSScrollView alloc] initWithFrame:NSMakeRect(0, 0, 400, 300)];
        NSTextView *v = [[NSTextView alloc] initWithFrame:NSMakeRect(0, 0, 400, 300)];
        s.documentView = v;
        [w.contentView addSubview:s];
        v.usesFindBar = YES;
        v.string = @"One two one TWO three one";
        [w makeFirstResponder:v];
        v.selectedRange = NSMakeRange(0, 0);
        [pb clearContents]; [pb setString:@"two" forType:NSPasteboardTypeString];
        Do(v, s, NSTextFinderActionShowFindInterface, @"show");
        printf("bar %g clip %g %g\n", s.findBarView.frame.size.height, s.contentView.frame.origin.y, s.contentView.frame.size.height);
        Do(v, s, NSTextFinderActionNextMatch, @"next");
        Do(v, s, NSTextFinderActionNextMatch, @"next");
        Do(v, s, NSTextFinderActionNextMatch, @"next (wraps)");
        Do(v, s, NSTextFinderActionPreviousMatch, @"previous (wraps)");
        v.selectedRange = NSMakeRange(8, 3);
        Do(v, s, NSTextFinderActionSetSearchString, @"use selection");
        printf("find pasteboard: %s\n", [[pb stringForType:NSPasteboardTypeString] UTF8String]);
        Do(v, s, NSTextFinderActionNextMatch, @"next");
        [pb clearContents]; [pb setString:@"absent" forType:NSPasteboardTypeString];
        Do(v, s, NSTextFinderActionNextMatch, @"no match");
        Do(v, s, NSTextFinderActionHideFindInterface, @"hide");
        [pb clearContents]; if (old) [pb setString:old forType:NSPasteboardTypeString];
    }
    return 0;
}
