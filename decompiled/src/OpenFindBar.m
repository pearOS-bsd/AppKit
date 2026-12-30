/* OpenFindBar.m — the text finder of a text view: the actions of the Find menu (NSTextFinderAction tags), the find pasteboard,
 * and the find bar at the top of the scroll view (32 pt, as Apple's).  Search ignores case and wraps.  The search string is read
 * from the find pasteboard when the finder is first used and then kept, as NSTextFinder does (test/find_probe.m).
 * Differences: the clip view is made shorter (AppKit keeps its frame and insets it); no incremental search, no options menu,
 * "Select All" selects the first match only. */
#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
#import <objc/runtime.h>
#import "NSView.h"
#import "NSScrollView.h"
#import "NSTextView.h"
#import "NSTextField.h"
#import "NSButton.h"
#import "NSWindow.h"
#import "NSPasteboard.h"
#import "NSGraphicsContext.h"

#define BAR 32.0
enum { OpenFindShow = 1, OpenFindNext = 2, OpenFindPrevious = 3, OpenFindReplaceAll = 4, OpenFindReplace = 5, OpenFindReplaceAndFind = 6,
       OpenFindSetString = 7, OpenFindSelectAll = 9, OpenFindHide = 11, OpenFindShowReplace = 12, OpenFindHideReplace = 13 };

@interface NSTextView (OpenFindActions)
- (void)performTextFinderAction:(id)sender;
@end
@interface NSObject (OpenFindTarget)
- (void)_openReplace:(NSString *)s;
- (void)scrollRangeToVisible:(NSRange)r;
@end

static char kBar, kBarView, kBarVisible;
static NSString *gFind;

static NSString *FindString(void)
{
    if (!gFind) gFind = [[[NSPasteboard pasteboardWithName:@"Apple CFPasteboard find"] stringForType:NSPasteboardTypeString] copy];
    return gFind;
}
static void SetFindString(NSString *s)
{
    gFind = [s copy];
    NSPasteboard *pb = [NSPasteboard pasteboardWithName:@"Apple CFPasteboard find"];
    [pb clearContents]; [pb setString:s forType:NSPasteboardTypeString];
}

@interface OpenFindBar : NSView { @public NSTextView *view; NSTextField *find, *replace; BOOL withReplace; } @end

@implementation NSScrollView (OpenFindBar)
- (NSView *)findBarView { return objc_getAssociatedObject(self, &kBarView); }
- (void)setFindBarView:(NSView *)v
{
    if ([self isFindBarVisible]) [self setFindBarVisible:NO];
    objc_setAssociatedObject(self, &kBarView, v, OBJC_ASSOCIATION_RETAIN);
}
- (BOOL)isFindBarVisible { return [objc_getAssociatedObject(self, &kBarVisible) boolValue]; }
- (void)setFindBarVisible:(BOOL)flag
{
    NSView *bar = [self findBarView];
    if (flag == [self isFindBarVisible] || !bar) return;
    objc_setAssociatedObject(self, &kBarVisible, @(flag), OBJC_ASSOCIATION_RETAIN);
    NSView *clip = (NSView *)[self contentView];
    CGRect c = [clip frame], b = [self bounds];
    CGFloat h = [bar frame].size.height;
    BOOL flipped = [self isFlipped];
    if (flag) {
        c.size.height -= h; if (flipped) c.origin.y += h;
        [bar setFrame:CGRectMake(0, flipped ? 0 : b.size.height - h, b.size.width, h)];
        [bar setAutoresizingMask:2 /* width */ | (flipped ? 32 : 8) /* stays at the top */];
        [self addSubview:bar];
    } else {
        c.size.height += h; if (flipped) c.origin.y -= h;
        [bar removeFromSuperview];
    }
    [clip setFrame:c];
    [self setNeedsDisplay:YES];
}
@end

static NSRange Search(NSString *text, NSString *s, NSRange from, BOOL backwards)
{
    NSUInteger n = [text length];
    NSStringCompareOptions o = NSCaseInsensitiveSearch | (backwards ? NSBackwardsSearch : 0);
    NSRange head = backwards ? NSMakeRange(0, MIN(from.location, n)) : NSMakeRange(MIN(NSMaxRange(from), n), n - MIN(NSMaxRange(from), n));
    NSRange r = [text rangeOfString:s options:o range:head];
    if (r.location == NSNotFound) r = [text rangeOfString:s options:o range:NSMakeRange(0, n)];		/* wrap around */
    return r;
}
static void Show(NSTextView *v, NSRange r)
{
    [v setSelectedRange:r];
    if ([v respondsToSelector:@selector(scrollRangeToVisible:)]) [(id)v scrollRangeToVisible:r];
}
static BOOL SelectionMatches(NSTextView *v, NSString *s)
{
    NSRange r = [v selectedRange];
    return r.length && [[[v string] substringWithRange:r] compare:s options:NSCaseInsensitiveSearch] == NSOrderedSame;
}

@implementation OpenFindBar
- (NSButton *)_button:(NSString *)title tag:(NSInteger)tag x:(CGFloat)x y:(CGFloat)y width:(CGFloat)w
{
    NSButton *b = [[NSButton alloc] initWithFrame:CGRectMake(x, y, w, 24)];
    [b setTitle:title]; [b setTag:tag]; [b setTarget:self]; [b setAction:@selector(_openPress:)];
    [b setAutoresizingMask:1 /* stays at the right */];
    [self addSubview:b];
    return b;
}
- (NSTextField *)_field:(NSString *)hint y:(CGFloat)y width:(CGFloat)w
{
    NSTextField *f = [[NSTextField alloc] initWithFrame:CGRectMake(8, y, w, 22)];
    [f setEditable:YES]; [f setBezeled:YES]; [f setPlaceholderString:hint]; [f setAutoresizingMask:2];
    [self addSubview:f];
    return f;
}
- (void)_openBuild:(BOOL)replacing
{
    NSString *f = [find stringValue] ?: FindString() ?: @"", *r = [replace stringValue] ?: @"";
    for (NSView *s in [[self subviews] copy]) [s removeFromSuperview];
    CGFloat w = [self frame].size.width, h = replacing ? 2 * BAR : BAR, top = h - 28;
    withReplace = replacing;
    [self setFrame:CGRectMake([self frame].origin.x, [self frame].origin.y, w, h)];
    find = [self _field:@"Search" y:top + 1 width:MAX(w - 180, 40)]; [find setStringValue:f];
    [find setTarget:self]; [find setAction:@selector(_openReturn:)];
    [self _button:@"<" tag:OpenFindPrevious x:w - 166 y:top width:30];
    [self _button:@">" tag:OpenFindNext x:w - 134 y:top width:30];
    [self _button:@"Done" tag:OpenFindHide x:w - 96 y:top width:88];
    replace = nil;
    if (replacing) {
        replace = [self _field:@"Replace" y:5 width:MAX(w - 180, 40)]; [replace setStringValue:r];
        [self _button:@"Replace" tag:OpenFindReplaceAndFind x:w - 166 y:4 width:86];
        [self _button:@"All" tag:OpenFindReplaceAll x:w - 76 y:4 width:68];
    }
}
- (void)_openReturn:(id)sender { [view performTextFinderAction:self]; }
- (NSInteger)tag { return OpenFindNext; }
- (void)_openPress:(id)sender
{
    if ([[find stringValue] length]) SetFindString([find stringValue]);
    [view performTextFinderAction:sender];
}
- (void)drawRect:(CGRect)dirty
{
    CGContextRef cg = [[NSGraphicsContext currentContext] CGContext]; if (!cg) return;
    CGContextSetRGBFillColor(cg, 40 / 255.0, 41 / 255.0, 43 / 255.0, 1); CGContextFillRect(cg, [self bounds]);
}
@end

@implementation NSTextView (OpenFind)
- (NSScrollView *)_openFindScroll
{
    for (NSView *v = [self superview]; v; v = [v superview]) if ([v isKindOfClass:[NSScrollView class]]) return (NSScrollView *)v;
    return nil;
}
- (void)_openShowFindBar:(BOOL)replacing
{
    NSScrollView *s = [self _openFindScroll]; if (!s || ![self usesFindBar]) return;
    OpenFindBar *bar = objc_getAssociatedObject(self, &kBar);
    if (!bar) {
        bar = [[OpenFindBar alloc] initWithFrame:CGRectMake(0, 0, [s bounds].size.width, BAR)]; bar->view = self;
        objc_setAssociatedObject(self, &kBar, bar, OBJC_ASSOCIATION_RETAIN);
    }
    if (bar->withReplace != replacing || !bar->find) { [s setFindBarVisible:NO]; [bar _openBuild:replacing]; }
    [s setFindBarView:bar];
    [s setFindBarVisible:YES];
    [[self window] makeFirstResponder:bar->find];
}
- (void)performTextFinderAction:(id)sender
{
    NSInteger tag = [sender respondsToSelector:@selector(tag)] ? [(id)sender tag] : 0;
    OpenFindBar *bar = objc_getAssociatedObject(self, &kBar);
    if (bar && [[bar->find stringValue] length] && sender == bar) SetFindString([bar->find stringValue]);
    NSString *s = FindString(), *with = bar ? [bar->replace stringValue] ?: @"" : @"";
    NSRange sel = [self selectedRange];
    switch (tag) {
    case OpenFindShow: [self _openShowFindBar:NO]; break;
    case OpenFindShowReplace: [self _openShowFindBar:YES]; break;
    case OpenFindHideReplace: [self _openShowFindBar:NO]; break;
    case OpenFindHide: [[self _openFindScroll] setFindBarVisible:NO]; [[self window] makeFirstResponder:self]; break;
    case OpenFindSetString:
        if (sel.length) { SetFindString([[self string] substringWithRange:sel]); [bar->find setStringValue:gFind]; [bar setNeedsDisplay:YES]; }
        break;
    case OpenFindNext: case OpenFindPrevious: case OpenFindSelectAll: {
        if (![s length]) break;
        NSRange r = Search([self string], s, tag == OpenFindSelectAll ? NSMakeRange(0, 0) : sel, tag == OpenFindPrevious);
        if (r.location != NSNotFound) Show(self, r);
        break; }
    case OpenFindReplace: case OpenFindReplaceAndFind: {
        if (![s length] || ![self isEditable]) break;
        if (SelectionMatches(self, s)) { [(id)self _openReplace:with]; }
        else if (tag == OpenFindReplace) break;
        if (tag == OpenFindReplaceAndFind) { NSRange r = Search([self string], s, [self selectedRange], NO); if (r.location != NSNotFound) Show(self, r); }
        break; }
    case OpenFindReplaceAll: {
        if (![s length] || ![self isEditable]) break;
        NSUInteger from = 0;
        for (;;) {
            NSString *text = [self string];
            if (from >= [text length]) break;
            NSRange r = [text rangeOfString:s options:NSCaseInsensitiveSearch range:NSMakeRange(from, [text length] - from)];
            if (r.location == NSNotFound) break;
            [self setSelectedRange:r]; [(id)self _openReplace:with];
            from = r.location + [with length];
        }
        break; }
    }
}
/* the older action of the Find menu: the same tags */
- (void)performFindPanelAction:(id)sender { [self performTextFinderAction:sender]; }
@end
