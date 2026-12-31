/*
 * NSWindow.m — 1:1 reimplementation of AppKit's NSWindow (data + responder core).
 * Addresses cite the macOS 27 arm64e disassembly under ../evidence/window.
 *
 * Shipping ivars: _auxiliaryStorage 0xc18, _wFlags 0xc20 (bit2 visible),
 * _styleMask 0xc24, _borderView 0xc28, _contentView 0xc2c, _delegate 0xc48 (weak).
 */
#import "NSWindow.h"
#import "OpenBackend.h"

enum : uint64_t { NSWindowWFlagVisible = 1u << 2, NSWindowWFlagViewsNeedDisplay = 1u << 30 };  /* _wFlags bit 2 (isVisible 0x184f1175c) */

@implementation NSWindow {
    NSString *_title;
    uint64_t _wFlags;                       /* 0xc20 */
    NSWindowStyleMask _styleMask;           /* 0xc24 */
    NSView *_contentView;                   /* 0xc2c */
    __weak id _delegate;                    /* 0xc48 */
    __weak NSResponder *_firstResponder;
    __weak NSView *_initialFirstResponder;
    BOOL _manualKeyViewLoop;
    CGRect _frame;
}

/* one display: the content rect is already in its coordinates */
- (instancetype)initWithContentRect:(CGRect)contentRect styleMask:(NSWindowStyleMask)style backing:(NSBackingStoreType)backingStoreType defer:(BOOL)flag screen:(id)screen
{
    return [self initWithContentRect:contentRect styleMask:style backing:backingStoreType defer:flag];
}

/* -[NSWindow initWithContentRect:styleMask:backing:defer:] */
- (instancetype)initWithContentRect:(CGRect)contentRect
                          styleMask:(NSWindowStyleMask)style
                            backing:(NSBackingStoreType)backingStoreType
                              defer:(BOOL)flag
{
    self = [super init];
    if (self) {
        _styleMask = style;
        _frame = contentRect;
        _title = @"";
        /* content view sized to the content rect; the border-view layer is stage2 */
        _contentView = [[NSView alloc] initWithFrame:CGRectMake(0, 0,
                                        contentRect.size.width, contentRect.size.height)];
        [_contentView performSelector:@selector(_setWindow:) withObject:self];
        /* the window is its own first responder until one is set (firstResponder 0x184f3676c) */
        _firstResponder = self;
    }
    return self;
}

/* -[NSWindow title] 0x184feb99c / setTitle: 0x184f37194
 * (shipping path reads/writes auxiliary storage and clears a _wFlags bit; we
 * keep the string directly. TODO(stage2): auxiliary-storage title.) */
- (NSString *)title { return _title ?: @""; }
- (void)setTitle:(NSString *)title
{
    _wFlags &= ~(1ull << 26);     /* clears the "title is hidden" flag, as the binary does */
    _title = [title copy] ?: @"";
}

/* -[NSWindow styleMask] 0x184f19958 (border view if present, else _styleMask). */
- (NSWindowStyleMask)styleMask { return _styleMask; }
- (void)setStyleMask:(NSWindowStyleMask)styleMask { _styleMask = styleMask; }

/* -[NSWindow contentView] 0x184f34b34 / setContentView: wires the view to this window. */
- (NSView *)contentView { return _contentView; }
- (void)setContentView:(NSView *)contentView
{
    _contentView = contentView;
    if ([contentView respondsToSelector:@selector(_setWindow:)]) [contentView performSelector:@selector(_setWindow:) withObject:self];
    /* TODO(stage2): swap under the border view and wire the subtree's window
     * link (NSView _setWindow:) so descendants report this window. */
}

/* -[NSWindow delegate] 0x184ff44c8 (weak) / setDelegate: 0x184f39694 (weak + KVO). */
- (id)delegate { return _delegate; }
- (void)setDelegate:(id)delegate { _delegate = delegate; }

/* -[NSWindow isVisible] 0x184f1175c (_wFlags bit 2). */
- (BOOL)isVisible { return (_wFlags & NSWindowWFlagVisible) != 0; }

- (void)makeKeyAndOrderFront:(id)sender { _wFlags |= NSWindowWFlagVisible; [self _openUseInitialFirstResponder]; OpenWindowOrderFront(self); /* the window server (wsd) is reached by the open backend; key state: stage2 */ }
- (BOOL)autorecalculatesKeyViewLoop { return !_manualKeyViewLoop; }
- (void)setAutorecalculatesKeyViewLoop:(BOOL)flag { _manualKeyViewLoop = !flag; }
- (NSView *)initialFirstResponder { return _initialFirstResponder; }
- (void)setInitialFirstResponder:(NSView *)view { _initialFirstResponder = view; }
/* the initial first responder becomes the first responder when the window is ordered front, not before */
- (void)_openUseInitialFirstResponder
{
    NSView *v = _initialFirstResponder;
    if (v && [self firstResponder] == (NSResponder *)self) [self makeFirstResponder:v];
}
- (void)selectNextKeyView:(id)sender
{
    NSResponder *r = [self firstResponder];
    NSView *next = [r isKindOfClass:[NSView class]] ? [(NSView *)r nextValidKeyView] : _initialFirstResponder;
    if (next) [self makeFirstResponder:next];
}
- (void)selectPreviousKeyView:(id)sender
{
    NSResponder *r = [self firstResponder];
    NSView *previous = [r isKindOfClass:[NSView class]] ? [(NSView *)r previousValidKeyView] : _initialFirstResponder;
    if (previous) [self makeFirstResponder:previous];
}
- (void)setFrameTopLeftPoint:(CGPoint)p
{
    _frame.origin = CGPointMake(p.x, p.y - _frame.size.height);
    OpenWindowMoved(self);
}
/* {0, 0}: the window stays, the answer is its own top left corner moved by the step; another point: the window's top left
 * corner goes there first.  The step is 29 points right and down (measured).  Points past the screen's edges: not measured. */
- (CGPoint)cascadeTopLeftFromPoint:(CGPoint)p
{
    if (p.x == 0 && p.y == 0) p = CGPointMake(CGRectGetMinX(_frame), CGRectGetMaxY(_frame));
    else [self setFrameTopLeftPoint:p];
    return CGPointMake(p.x + 29, p.y - 29);
}
- (void)orderOut:(id)sender { _wFlags &= ~NSWindowWFlagVisible; OpenWindowOrderOut(self); }
/* a window ordered back is visible but is not the key window */
- (void)orderBack:(id)sender { _wFlags |= NSWindowWFlagVisible; OpenWindowDisplay(self); }
/* close: the notification, then out of the screen; a window that is released when closed is released by its owner's reference here (ARC) */
- (void)close
{
    [[NSNotificationCenter defaultCenter] postNotificationName:@"NSWindowWillCloseNotification" object:self];
    [self orderOut:nil];
}
- (BOOL)viewsNeedDisplay { return (_wFlags & NSWindowWFlagViewsNeedDisplay) != 0; }
- (void)setViewsNeedDisplay:(BOOL)flag { if (flag) _wFlags |= NSWindowWFlagViewsNeedDisplay; else _wFlags &= ~NSWindowWFlagViewsNeedDisplay; }
/* a view of this window was invalidated: the flag stays until the window is displayed; the drawing itself happens when the run loop is next idle (as the layers of AppKit are drawn in the commit of the transaction, not by the call) */
- (void)_openViewDidDirty { _wFlags |= NSWindowWFlagViewsNeedDisplay; OpenWindowScheduleDisplay(self); }
- (void)displayIfNeeded { if (_wFlags & NSWindowWFlagViewsNeedDisplay) OpenWindowDisplay(self); }
/* the drawing that the views asked for and that has not happened yet is done before a view is read back (cacheDisplayInRect: on Apple's AppKit draws the pending views first: 4 calls of drawRect: for a content view with one subview, the first time, 2 afterwards).
 * A window that is not on the screen has a backing store too: the views are drawn into a bitmap of the size of the content. */
- (void)_openFlushPending
{
    if (!(_wFlags & NSWindowWFlagViewsNeedDisplay) || !_contentView) return;
    if (OpenWindowIsOnScreen(self)) { OpenWindowDisplay(self); return; }
    CGRect b = [_contentView frame]; size_t pw = (size_t)ceil(b.size.width), ph = (size_t)ceil(b.size.height);
    if (pw && ph) {
        CGColorSpaceRef cs = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
        CGContextRef cg = CGBitmapContextCreate(NULL, pw, ph, 8, 0, cs, (CGBitmapInfo)kCGImageAlphaPremultipliedFirst | kCGBitmapByteOrder32Little);
        CGColorSpaceRelease(cs);
        if (cg) { OpenDrawViewTree(_contentView, cg); CGContextRelease(cg); }
    }
    [_contentView _openClearDirtyTree]; _wFlags &= ~NSWindowWFlagViewsNeedDisplay;
}
- (void)display { OpenWindowDisplay(self); }

/* the frame of the content in screen coordinates (origin lower left), for the open backend */
- (CGRect)_openFrame { return _frame; }
- (void)_openSetFrame:(CGRect)f { _frame = f; }

/* -[NSWindow firstResponder] 0x184f3676c: stored responder, or the window itself. */
- (NSResponder *)firstResponder { return _firstResponder ?: self; }

/* -[NSWindow makeFirstResponder:] 0x184fe9d04 -> _makeFirstResponder helper 0x188051dd0.
 * The helper body is stage2; this is the documented resign/become contract it
 * implements: ask the current responder to resign, the new one to become, and
 * fall back to the window itself when the new one refuses or is nil. */
- (BOOL)makeFirstResponder:(NSResponder *)responder
{
    if (_firstResponder == responder)
        return YES;

    NSResponder *current = _firstResponder;
    if (current && ![current resignFirstResponder])
        return NO;

    if (responder == nil) {
        _firstResponder = self;
        return YES;
    }
    if (![responder becomeFirstResponder]) {
        _firstResponder = self;
        return NO;
    }
    _firstResponder = responder;
    return YES;
}

@end

/* what an application tells a window about itself; kept, state restoration is not implemented */
#import <objc/runtime.h>
@implementation NSWindow (OpenWindowProperties)
- (NSString *)identifier { return objc_getAssociatedObject(self, @selector(identifier)); }
- (void)setIdentifier:(NSString *)v { objc_setAssociatedObject(self, @selector(identifier), v, OBJC_ASSOCIATION_COPY); }
- (Class)restorationClass { return objc_getAssociatedObject(self, @selector(restorationClass)); }
- (void)setRestorationClass:(Class)v { objc_setAssociatedObject(self, @selector(restorationClass), v, OBJC_ASSOCIATION_ASSIGN); }
- (BOOL)isExcludedFromWindowsMenu { return [objc_getAssociatedObject(self, @selector(isExcludedFromWindowsMenu)) boolValue]; }
- (void)setExcludedFromWindowsMenu:(BOOL)v { objc_setAssociatedObject(self, @selector(isExcludedFromWindowsMenu), @(v), OBJC_ASSOCIATION_RETAIN); }
@end
