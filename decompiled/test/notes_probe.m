// notes_probe.m - what a note application (Stickies) asks of AppKit, printed line by line so that
// Apple's AppKit and ours can be compared: window cascading, key view loop, initial first responder,
// reading and writing RTF / RTFD through NSTextView.
#import <Cocoa/Cocoa.h>

static void rect(const char *what, NSRect r)
{
    printf("%s %g %g %g %g\n", what, r.origin.x, r.origin.y, r.size.width, r.size.height);
}

static NSWindow *window(CGFloat x, CGFloat y, CGFloat w, CGFloat h)
{
    NSWindow *win = [[NSWindow alloc] initWithContentRect:NSMakeRect(x, y, w, h)
        styleMask:NSWindowStyleMaskBorderless backing:NSBackingStoreBuffered defer:NO];
    win.releasedWhenClosed = NO;
    return win;
}

static void cascade(void)
{
    NSWindow *a = window(100, 300, 300, 200);
    [a setFrameTopLeftPoint:NSMakePoint(40, 600)];
    rect("topleft frame", a.frame);
    NSPoint p = [a cascadeTopLeftFromPoint:NSZeroPoint];
    printf("cascade zero -> %g %g\n", p.x, p.y);
    rect("cascade zero frame", a.frame);
    NSWindow *b = window(100, 300, 300, 200);
    NSPoint q = [b cascadeTopLeftFromPoint:p];
    printf("cascade next -> %g %g\n", q.x, q.y);
    rect("cascade next frame", b.frame);
    NSWindow *c = window(100, 300, 300, 200);
    NSPoint r = [c cascadeTopLeftFromPoint:q];
    printf("cascade third -> %g %g\n", r.x, r.y);
    rect("cascade third frame", c.frame);
}

@interface Key : NSView
@end
@implementation Key
- (BOOL)acceptsFirstResponder { return YES; }
@end

static const char *name(id o, NSView *a, NSView *b, NSView *c, NSWindow *w)
{
    return o == nil ? "nil" : o == a ? "a" : o == b ? "b" : o == c ? "c" : o == w ? "window" : "other";
}

static void keys(void)
{
    NSWindow *w = window(100, 300, 300, 200);
    Key *a = [[Key alloc] initWithFrame:NSMakeRect(0, 0, 10, 10)];
    Key *b = [[Key alloc] initWithFrame:NSMakeRect(20, 0, 10, 10)];
    NSView *c = [[NSView alloc] initWithFrame:NSMakeRect(40, 0, 10, 10)];
    [w.contentView addSubview:a];
    [w.contentView addSubview:b];
    [w.contentView addSubview:c];
    w.autorecalculatesKeyViewLoop = NO;
    a.nextKeyView = c;
    c.nextKeyView = b;
    b.nextKeyView = a;
    printf("next a %s c %s previous b %s a %s\n", name(a.nextKeyView, a, b, c, w), name(c.nextKeyView, a, b, c, w),
        name(b.previousKeyView, a, b, c, w), name(a.previousKeyView, a, b, c, w));
    printf("valid next a %s previous a %s\n", name(a.nextValidKeyView, a, b, c, w), name(a.previousValidKeyView, a, b, c, w));
    w.initialFirstResponder = b;
    printf("initial %s first before order %s\n", name(w.initialFirstResponder, a, b, c, w), name(w.firstResponder, a, b, c, w));
    [w makeKeyAndOrderFront:nil];
    printf("first after order %s\n", name(w.firstResponder, a, b, c, w));
    [w selectNextKeyView:nil];
    printf("select next %s\n", name(w.firstResponder, a, b, c, w));
    [w selectNextKeyView:nil];
    printf("select next %s\n", name(w.firstResponder, a, b, c, w));
    [w selectPreviousKeyView:nil];
    printf("select previous %s\n", name(w.firstResponder, a, b, c, w));
    [w orderOut:nil];
}

static void rtfd(void)
{
    NSString *dir = [NSTemporaryDirectory() stringByAppendingPathComponent:@"notes_probe.rtfd"];
    [[NSFileManager defaultManager] removeItemAtPath:dir error:NULL];
    NSTextView *t = [[NSTextView alloc] initWithFrame:NSMakeRect(0, 0, 200, 100)];
    t.richText = YES;
    t.string = @"note one\nnote two";
    printf("write %d\n", [t writeRTFDToFile:dir atomically:YES]);
    for (NSString *f in [[[NSFileManager defaultManager] contentsOfDirectoryAtPath:dir error:NULL] sortedArrayUsingSelector:@selector(compare:)])
        printf("file %s\n", f.UTF8String);
    t.string = @"note one\nnote two\n";
    printf("write again not atomically %d\n", [t writeRTFDToFile:dir atomically:NO]);
    [[NSFileManager defaultManager] removeItemAtPath:dir error:NULL];
    printf("write new not atomically %d\n", [t writeRTFDToFile:dir atomically:NO]);
    t.string = @"note one\nnote two";
    printf("write over %d\n", [t writeRTFDToFile:dir atomically:NO]);
    NSTextView *e = [[NSTextView alloc] initWithFrame:NSMakeRect(0, 0, 200, 100)];
    e.richText = YES;
    NSString *empty = [NSTemporaryDirectory() stringByAppendingPathComponent:@"notes_probe_empty.rtfd"];
    [[NSFileManager defaultManager] removeItemAtPath:empty error:NULL];
    printf("write empty %d files %lu\n", [e writeRTFDToFile:empty atomically:NO],
        (unsigned long)[[[NSFileManager defaultManager] contentsOfDirectoryAtPath:empty error:NULL] count]);
    [[NSFileManager defaultManager] removeItemAtPath:empty error:NULL];
    for (int rich = 0; rich < 2; rich++) {
        NSTextView *m = [[NSTextView alloc] initWithFrame:NSMakeRect(0, 0, 200, 100)];
        m.richText = rich;
        m.string = @"ab";
        m.font = [NSFont fontWithName:@"Menlo-Regular" size:11];
        m.selectedRange = NSMakeRange(1, 0);
        m.selectedRange = NSMakeRange(2, 0);
        [m insertText:@"c" replacementRange:NSMakeRange(NSNotFound, 0)];
        NSFont *mf = [m.textStorage attribute:NSFontAttributeName atIndex:2 effectiveRange:NULL];
        printf("typed %s font %s %g of the view %s\n", m.string.UTF8String, mf.fontName.UTF8String, mf.pointSize, m.font.fontName.UTF8String);
    }
    NSTextView *u = [[NSTextView alloc] initWithFrame:NSMakeRect(0, 0, 200, 100)];
    u.richText = YES;
    u.string = @"old";
    printf("read %d\n", [u readRTFDFromFile:dir]);
    printf("string %s\n", [[u.string stringByReplacingOccurrencesOfString:@"\n" withString:@"|"] UTF8String]);
    printf("read missing %d string %s\n", [u readRTFDFromFile:@"/nonexistent.rtfd"], [[u.string stringByReplacingOccurrencesOfString:@"\n" withString:@"|"] UTF8String]);
    NSData *rtf = [u RTFFromRange:NSMakeRange(0, 4)];
    printf("rtf prefix %.5s\n", (const char *)rtf.bytes);
    [u replaceCharactersInRange:NSMakeRange(0, 4) withRTF:rtf];
    printf("after replace %s\n", [[u.string stringByReplacingOccurrencesOfString:@"\n" withString:@"|"] UTF8String]);
    printf("rtfd data %d\n", [u RTFDFromRange:NSMakeRange(0, u.string.length)].length > 0);
    [[NSFileManager defaultManager] removeItemAtPath:dir error:NULL];
}

int main(void)
{
    @autoreleasepool {
        setvbuf(stdout, NULL, _IONBF, 0);
        [NSApplication sharedApplication];
        cascade();
        keys();
        rtfd();
    }
    return 0;
}
