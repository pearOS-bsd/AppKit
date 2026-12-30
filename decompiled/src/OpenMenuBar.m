/* OpenMenuBar.m — the main menu of the application as a bar at the top of the screen (a window of wsd), pull-down menus (modal loop, submenus open beside the item), actions sent along the responder chain, key equivalents with the command key */
#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import "NSColor.h"
#import "NSGraphicsContext.h"
#import "NSEvent.h"
#import "NSWindow.h"
#import "NSView.h"
#import "NSApplication.h"
#import "NSMenu.h"
#import "NSMenuItem.h"
#import "NSFont.h"
#import "OpenBackend.h"
#include <string.h>

@interface NSWindow (OpenFrame3) - (CGRect)_openFrame; @end
@interface NSApplication (OpenModalDecl) - (NSInteger)runModalForWindow:(NSWindow *)w; - (void)stopModalWithCode:(NSInteger)c; @end
@interface NSMenuItem (OpenHidden) - (BOOL)isHidden; @end


static void Txt(CGContextRef cg, NSString *t, CGFloat x, CGFloat cy, BOOL bold, CGFloat alpha)
{
    NSDictionary *at = @{ NSFontAttributeName: bold ? [NSFont boldSystemFontOfSize:13] : [NSFont systemFontOfSize:13], NSForegroundColorAttributeName: [NSColor colorWithCalibratedWhite:1 alpha:alpha] };
    CGSize ts = [t sizeWithAttributes:at]; [t drawAtPoint:CGPointMake(x, cy - ts.height / 2) withAttributes:at];
}
static CGFloat TxtW(NSString *t, BOOL bold) { return [t sizeWithAttributes:@{ NSFontAttributeName: bold ? [NSFont boldSystemFontOfSize:13] : [NSFont systemFontOfSize:13] }].width; }

/* ---- the action along the responder chain ---- */
static BOOL TrySend(id obj, SEL a, id from) { if (obj && [obj respondsToSelector:a]) { ((void(*)(id, SEL, id))objc_msgSend)(obj, a, from); return YES; } return NO; }
void OpenSendAction(SEL a, id target, id from)
{
    if (!a) return;
    if (target) { TrySend(target, a, from); return; }
    NSWindow *kw = OpenKeyWindow(); id r = [kw firstResponder];
    for (int i = 0; r && i < 30; i++, r = [r nextResponder]) if (TrySend(r, a, from)) return;
    if (TrySend(kw, a, from)) return;
    if (TrySend([kw delegate], a, from)) return;
    if ([kw respondsToSelector:@selector(windowController)] && TrySend([kw performSelector:@selector(windowController)], a, from)) return;
    id wc = [kw respondsToSelector:@selector(windowController)] ? [kw performSelector:@selector(windowController)] : nil;
    if (wc && [wc respondsToSelector:@selector(document)] && TrySend([wc performSelector:@selector(document)], a, from)) return;
    if (TrySend(NSApp, a, from)) return;
    if (TrySend([NSApp delegate], a, from)) return;
    Class dcc = NSClassFromString(@"NSDocumentController"); if (dcc) TrySend([dcc performSelector:@selector(sharedDocumentController)], a, from);
}

@implementation NSApplication (OpenKeyWindow)
- (NSWindow *)keyWindow { return OpenKeyWindow(); }
- (NSWindow *)mainWindow { return OpenKeyWindow(); }
@end

/* the modifiers of an item: its mask, and shift for an upper case key equivalent */
static NSUInteger OpenItemModifiers(NSMenuItem *it)
{
    NSString *k = [it keyEquivalent];
    BOOL upper = [k length] && ![k isEqualToString:[k lowercaseString]];
    return ([it keyEquivalentModifierMask] & 0x1e0000) | (upper ? 0x20000 : 0);
}
/* ---- a list of menu items ---- */
@interface OpenMenuList : NSView { @public NSArray *items; NSInteger hot; CGFloat W; } @end
@implementation OpenMenuList
- (BOOL)acceptsFirstResponder { return YES; }
- (BOOL)_openGlass { return YES; }			/* the window server draws the material under the (transparent) window */
- (CGFloat)_rowY:(NSInteger)i { CGFloat y = 5; for (NSInteger k = 0; k < i; k++) y += [items[k] isSeparatorItem] ? 11 : 24; return y; }
- (CGFloat)_rowH:(NSInteger)i { return [items[i] isSeparatorItem] ? 11 : 24; }
/* the menus of the theme (WsdMacTheme.m): rows 24 pt, separators 11, 5 pt above and below, the highlighted row the accent 5 pt in from the sides with radius 8, separators 16 pt in (white 14 %), text controlText */
- (void)drawRect:(CGRect)dirty
{
    CGContextRef cg = [[NSGraphicsContext currentContext] CGContext]; if (!cg) return;
    CGRect b = [self bounds];
    for (NSInteger i = 0; i < (NSInteger)[items count]; i++) {
        NSMenuItem *it = items[i]; CGFloat top = [self _rowY:i], h = [self _rowH:i];
        CGRect r = CGRectMake(0, b.size.height - top - h, b.size.width, h);
        if ([it isSeparatorItem]) { CGContextSetRGBFillColor(cg, 1, 1, 1, 0.14); CGContextFillRect(cg, CGRectMake(16, r.origin.y + h / 2 - 0.5, b.size.width - 31, 1)); continue; }
        BOOL en = [it isEnabled], isHot = i == hot && en;
        if (isHot) { CGPathRef hp = CGPathCreateWithRoundedRect(CGRectInset(r, 5, 0), 8, 8, NULL); CGContextSetRGBFillColor(cg, 0, 122 / 255.0, 1, 1); CGContextAddPath(cg, hp); CGContextFillPath(cg); CGPathRelease(hp); }
        CGFloat a = en ? (isHot ? 1.0 : 0.85) : 0.25, cy = r.origin.y + h / 2;
        if ([it state] == 1) Txt(cg, @"✓", 7, cy, NO, a);
        Txt(cg, [it title] ?: @"", 24, cy, NO, a);
        NSString *k = [it keyEquivalent]; if ([k length]) { NSUInteger mm = OpenItemModifiers(it); NSString *ks = [NSString stringWithFormat:@"%@%@%@%@%@", mm & 0x40000 ? @"⌃" : @"", mm & 0x80000 ? @"⌥" : @"", mm & 0x20000 ? @"⇧" : @"", mm & 0x100000 ? @"⌘" : @"", [k uppercaseString]]; Txt(cg, ks, b.size.width - 16 - TxtW(ks, NO), cy, NO, a * 0.7); }
        if ([it submenu]) Txt(cg, @"›", b.size.width - 22, cy, NO, isHot ? 1.0 : (en ? 0.6 : 0.25));
    }
}
- (NSInteger)_idx:(NSEvent *)e { CGPoint p = [e locationInWindow]; CGFloat y = [self frame].size.height - p.y; for (NSInteger i = 0; i < (NSInteger)[items count]; i++) { CGFloat t = [self _rowY:i]; if (y >= t && y < t + [self _rowH:i]) return [items[i] isSeparatorItem] ? -1 : i; } return -1; }
- (void)mouseMoved:(NSEvent *)e { NSInteger i = [self _idx:e]; if (i != hot) { hot = i; [self display]; } }
- (void)mouseDown:(NSEvent *)e { NSInteger i = [self _idx:e]; if (i >= 0 && [items[i] isEnabled]) [NSApp stopModalWithCode:1000 + i]; }
- (void)keyDown:(NSEvent *)e { if ([e keyCode] == 53) [NSApp stopModalWithCode:-1000]; }
- (void)_openFocusOut { [NSApp stopModalWithCode:-1000]; }
@end

/* the item chosen in a menu shown at (x, y): y up, the top left corner of the list; submenus open to the right of their item */
NSMenuItem *PopupMenu(NSMenu *m, CGFloat x, CGFloat y)
{
    NSMutableArray *vis = [NSMutableArray new]; for (NSMenuItem *it in [m itemArray]) if (![it respondsToSelector:@selector(isHidden)] || ![it isHidden]) [vis addObject:it];
    CGFloat W = 120; for (NSMenuItem *it in vis) { CGFloat w = 21 + TxtW([it title] ?: @"", NO) + ([[it keyEquivalent] length] ? 44 : 0) + ([it submenu] ? 20 : 0) + 24; if (w > W) W = w; }
    CGFloat H = 10; for (NSMenuItem *it in vis) H += [it isSeparatorItem] ? 11 : 24;
    NSWindow *w = [[NSWindow alloc] initWithContentRect:CGRectMake(x, y - H, W, H) styleMask:0 backing:NSBackingStoreBuffered defer:NO];
    OpenMenuList *v = [[OpenMenuList alloc] initWithFrame:CGRectMake(0, 0, W, H)]; v->items = vis; v->hot = -1; v->W = W; [w setContentView:v]; [w makeFirstResponder:v];
    NSInteger r = [NSApp runModalForWindow:w]; if (r < 1000) return nil;
    NSMenuItem *it = vis[r - 1000];
    if ([it submenu]) { CGFloat top = 5; for (NSInteger k = 0; k < r - 1000; k++) top += [vis[k] isSeparatorItem] ? 11 : 24; return PopupMenu([it submenu], x + W - 4, y - top + 4); }
    return it;
}

/* ---- the bar: handed to the window server, as AppKit of macOS 26 does ----
 * The application does not put a bar on the screen.  It draws the titles into a window of its own that stays off the screen and hands it to the window server with SetMenuBars
 * (operation 96 of SLSTransactionSetMenuBars: OpenMenuBarHandOver), with where each title ends; the window server shows the bar of the active application in its window
 * "Menubar", puts the pear of pearOS in the logo cell (it takes the ink of whatever is drawn there) and sends the clicks on the bar to this window (docs/development/MENUBAR.md).
 * The cells as AppKit lays them out (measured on the Mac: research/menubar-wire): the logo cell from 10 to 44, then each title with 11 pt on both sides, the application's name bold. */
static NSMenu *sMenu; static NSMutableArray *sRects; static NSWindow *sBarWin; static NSInteger sHot = -1;
static NSString *TopTitle(NSMenuItem *it) { NSString *t = [it title]; if (![t length] && [it submenu]) t = [[it submenu] title]; return t ?: @""; }
@interface OpenBarView : NSView @end
@implementation OpenBarView
- (void)drawRect:(CGRect)dirty
{
    CGContextRef cg = [[NSGraphicsContext currentContext] CGContext]; if (!cg) return;
    CGRect b = [self bounds];
    sRects = [NSMutableArray new];
    [sRects addObject:[NSValue valueWithRange:NSMakeRange(10, 34)]];
    CGContextSetRGBFillColor(cg, 1, 1, 1, 1); CGContextFillEllipseInRect(cg, CGRectMake(21, 9, 11, 12));		/* the logo's place: the window server draws the pear there, in this ink */
    CGFloat x = 44; NSInteger i = 0;
    for (NSMenuItem *it in [sMenu itemArray]) {
        NSString *t = TopTitle(it); BOOL bold = i == 0; CGFloat w = ceil(TxtW(t, bold)) + 22;
        if (i + 1 == sHot) { CGPathRef hp = CGPathCreateWithRoundedRect(CGRectMake(x - 5, b.size.height - 27, w + 10, 24), 12, 12, NULL); CGContextSetRGBFillColor(cg, 1, 1, 1, 0.13); CGContextAddPath(cg, hp); CGContextFillPath(cg); CGPathRelease(hp); }
        [sRects addObject:[NSValue valueWithRange:NSMakeRange((NSUInteger)x, (NSUInteger)w)]];
        Txt(cg, t, x + 11, b.size.height / 2, bold, 1.0); x += w; i++;
    }
}
- (void)mouseDown:(NSEvent *)e
{
    CGFloat px = [e locationInWindow].x; NSInteger i = 0;
    for (NSValue *v in sRects) { NSRange r = [v rangeValue]; if (px >= r.location && px < r.location + r.length) break; i++; }
    if (i == 0 || i >= (NSInteger)[sRects count]) return;		/* the logo cell: the system menu is the window server's (not here yet) */
    NSMenuItem *top = [sMenu itemArray][i - 1]; if (![top submenu]) return;
    NSRange r = [sRects[i] rangeValue];
    sHot = i; OpenWindowDisplay(sBarWin);					/* the open title gets its highlight in the image */
    NSMenuItem *chosen = PopupMenu([top submenu], r.location, [sBarWin _openFrame].origin.y - 1);
    sHot = -1; OpenWindowDisplay(sBarWin);
    if (chosen) OpenSendAction([chosen action], [chosen target], chosen);
}
@end

/* draws the bar into its window (never ordered in) and hands it over when the titles moved */
void OpenMenuBarUpdate(void)
{
    if (!sBarWin) return;
    OpenWindowDisplay(sBarWin);
    int32_t brk[64]; int n = 0; for (NSValue *v in sRects) if (n < 64) { NSRange r = [v rangeValue]; brk[n++] = (int32_t)(r.location + r.length); }
    static int32_t last[64]; static int lastn = -1;
    if (n && (n != lastn || memcmp(last, brk, sizeof(int32_t) * (size_t)n))) { if (OpenMenuBarHandOver(sBarWin, brk, n) == 0) { memcpy(last, brk, sizeof(int32_t) * (size_t)n); lastn = n; } }
}

void OpenMenuBarShow(void)
{
    sMenu = [NSApp mainMenu]; if (getenv("OPEN_DEBUG")) fprintf(stderr, "open: menubar: mainMenu %p items %lu\n", (__bridge void *)sMenu, (unsigned long)[[sMenu itemArray] count]);
    if (!sMenu || ![[sMenu itemArray] count]) return;
    if (!sBarWin) {
        CGFloat sh = OpenScreenHeight();
        NSWindow *w = [[NSWindow alloc] initWithContentRect:CGRectMake(0, sh - 30, OpenScreenWidth(), 30) styleMask:0 backing:NSBackingStoreBuffered defer:NO];
        [w setContentView:[[OpenBarView alloc] initWithFrame:CGRectMake(0, 0, OpenScreenWidth(), 30)]]; sBarWin = w; OpenWindowEnsure(w);
    }
    OpenMenuBarUpdate();
}

/* command + key: the item of the menus with that key equivalent */
static NSMenuItem *FindKey(NSMenu *m, NSString *k, NSUInteger modifiers)
{
    for (NSMenuItem *it in [m itemArray]) {
        if ([[it keyEquivalent] caseInsensitiveCompare:k] == NSOrderedSame && [[it keyEquivalent] length] && [it isEnabled] && OpenItemModifiers(it) == modifiers) return it;
        if ([it submenu]) { NSMenuItem *f = FindKey([it submenu], k, modifiers); if (f) return f; }
    }
    return nil;
}
BOOL OpenMenuKeyEquivalent(int kc, NSUInteger modifiers)
{
    static const char *pl = "asdfhgzxcv\0bqweryt123465=97-80]ou[ip\0lj'k;\\,/nm.\0\0`";
    NSMenu *root = sMenu ?: [NSApp mainMenu];
    if (!root || kc >= 51 || !pl[kc]) return NO;
    NSMenuItem *it = FindKey(root, [NSString stringWithFormat:@"%c", pl[kc]], modifiers & 0x1e0000); if (getenv("OPEN_DEBUG")) fprintf(stderr, "open: keyequiv %c -> %s action %s\n", pl[kc], it ? [[it title] UTF8String] : "none", it && [it action] ? sel_getName([it action]) : "-"); if (!it || ![it action]) return NO;
    OpenSendAction([it action], [it target], it); return YES;
}
