/*
 * NSView.m — 1:1 reimplementation of AppKit's NSView (structural core).
 * Addresses cite the macOS 27 arm64e disassembly under ../evidence.
 *
 * Measured ivar offsets (from _OBJC_IVAR_$_NSView.*, macOS 27 arm64e):
 *   _vFlags    (w, @0xac0)   bit 0x800000 set by initWithFrame:; isFlipped = bit 11
 *   _subviews  (@0xacc)      NSMutableArray *, nil until first child
 *   _frame     (@0xad0)      CGRect
 *   _bounds    (@0xad4)      CGRect
 *   _superview (@0xad8)      NSView *, not owning (NSViewSuperviewIsWeak default NO)
 *   _window    (@0xae8)      NSWindow *, not owning
 */
#import "NSView.h"
#import "NSWindow.h"
#import <objc/runtime.h>

extern void _NSAddKeyValueDependency(id object, NSString *key);
/* _NSViewValidateRect normalises a CGRect (NaN/inf guard, negative size).
 * Provided by AppKit; the test harness supplies a plain pass-through. */
extern CGRect _NSViewValidateRect(CGRect r);

/* NSView._vFlags bit for isFlipped (byte[1] bit 3 == word bit 11). */
enum { NSViewVFlagInitialised = 0x00800000u };

@interface NSView ()
- (void)_setSuperview:(nullable NSView *)sv;
- (void)_setWindow:(nullable NSWindow *)window;
- (CGPoint)_convertPointFromSuperview:(CGPoint)p;
@end

@implementation NSView {
    uint32_t _vFlags;                       /* 0xac0 */
    NSMutableArray<NSView *> *_subviews;     /* 0xacc */
    CGRect _frame;                           /* 0xad0 */
    CGRect _bounds;                          /* 0xad4 */
    __unsafe_unretained NSView *_superview;  /* 0xad8 */
    __unsafe_unretained NSWindow *_window;   /* 0xae8 */
    /* display state (see OpenDisplay.m): the part of the view that needs drawing, and the rectangle of the pass that is drawing now */
    BOOL _openHidden;
    BOOL _openNeeds;  CGRect _openDirty;  BOOL _openDrawing;  CGRect _openBeing;
    NSUInteger _autoresizingMask;
    BOOL _noAutoresizeSubviews;
    NSString *_identifier;
    CGRect _exactFrame, _givenFrame;    /* autoresizing: the frame before rounding, and the rounded one it produced */
    __weak NSView *_nextKeyView;
    __weak NSView *_previousKeyView;
}

/* as on macOS: init is initWithFrame: with an empty frame, so a subclass set up there is set up either way */
- (instancetype)init { return [self initWithFrame:CGRectZero]; }

/* -[NSView initWithFrame:]  — evidence: 0x184f0eec8 */
- (instancetype)initWithFrame:(CGRect)frameRect
{
    frameRect = _NSViewValidateRect(frameRect);
    /* _NSViewCommonPreInitialization(self) @0x184f0ef00 — layer/geometry prep (stage2) */
    self = [super init];
    if (self) {
        _frame = frameRect;
        /* bounds starts with frame's size, origin zero (str q0=[_frame.size] -> [_bounds.size]) */
        _bounds = CGRectMake(0, 0, frameRect.size.width, frameRect.size.height);
        /* helpers @0x18803dfe0 / @0x188041940 / @0x1880a76f0 — layer host wiring (stage2) */
        _vFlags |= NSViewVFlagInitialised;   /* orr w9,#0x800000 */
    }
    return self;
}

#pragma mark - Geometry

/* -[NSView frame]  — evidence: 0x184f2992c  (KVO deps frameOrigin, frameSize) */
- (CGRect)frame
{
    _NSAddKeyValueDependency(self, @"frameOrigin");
    _NSAddKeyValueDependency(self, @"frameSize");
    return _frame;
}

/* -[NSView bounds]  — evidence: 0x184f125c4  (KVO deps boundsOrigin, boundsSize) */
- (CGRect)bounds
{
    _NSAddKeyValueDependency(self, @"boundsOrigin");
    _NSAddKeyValueDependency(self, @"boundsSize");
    return _bounds;
}

/* -[NSView setFrame:]  — evidence: 0x184f33d9c
 * Observable core: validate, early-out when unchanged, store into _frame.
 * TODO(stage2): _NSViewLayoutFeedbackLoopDebugger (@0x184f33e0c), layer origin/
 * size push (@0x1880a5560/@0x1880a55a0), os_unfair_lock _vFlags toggles,
 * NSViewFrameDidChangeNotification. */
- (void)setFrame:(CGRect)frameRect
{
    frameRect = _NSViewValidateRect(frameRect);
    if (CGRectEqualToRect(frameRect, _frame))
        return;
    /* an unscaled view (bounds size = frame size) keeps its scale: the bounds follow the frame (as AppKit does) */
    if (_bounds.size.width == _frame.size.width && _bounds.size.height == _frame.size.height)
        _bounds.size = frameRect.size;
    CGSize old = _frame.size;
    _frame = frameRect;
    if (!CGSizeEqualToSize(old, frameRect.size)) [self resizeSubviewsWithOldSize:old];
}
- (void)setFrameSize:(CGSize)size { [self setFrame:CGRectMake(_frame.origin.x, _frame.origin.y, size.width, size.height)]; }
- (void)setFrameOrigin:(CGPoint)origin { [self setFrame:CGRectMake(origin.x, origin.y, _frame.size.width, _frame.size.height)]; }

- (NSUInteger)autoresizingMask { return _autoresizingMask; }
- (void)setAutoresizingMask:(NSUInteger)mask { _autoresizingMask = mask; }
- (BOOL)autoresizesSubviews { return !_noAutoresizeSubviews; }
- (void)setAutoresizesSubviews:(BOOL)flag { _noAutoresizeSubviews = !flag; }
- (NSString *)identifier { return _identifier; }
- (void)setIdentifier:(NSString *)identifier { _identifier = [identifier copy]; }

- (void)resizeSubviewsWithOldSize:(CGSize)oldSize
{
    if (_noAutoresizeSubviews) return;
    for (NSView *v in [_subviews copy]) [v resizeWithOldSuperviewSize:oldSize];
}

/* one axis: the change of the superview's size is shared by the flexible parts (the margin before, the size, the margin after)
 * in proportion to what they measure; when they are all 0, equally */
static void Resize(CGFloat *pos, CGFloat *len, CGFloat oldSuper, CGFloat newSuper, BOOL before, BOOL size, BOOL after)
{
    int n = before + size + after; CGFloat delta = newSuper - oldSuper;
    if (!n || delta == 0) return;
    CGFloat total = (before ? *pos : 0) + (size ? *len : 0) + (after ? oldSuper - *pos - *len : 0);
    CGFloat a = before ? (total ? delta * *pos / total : delta / n) : 0;
    CGFloat b = size ? (total ? delta * *len / total : delta / n) : 0;
    *pos += a; *len += b;
}
- (void)resizeWithOldSuperviewSize:(CGSize)oldSize
{
    NSUInteger m = _autoresizingMask;
    if (!(m & 0x3f) || !_superview) return;
    CGSize s = _superview->_frame.size;
    CGRect e = CGRectEqualToRect(_frame, _givenFrame) ? _exactFrame : _frame;
    Resize(&e.origin.x, &e.size.width, oldSize.width, s.width, (m & 1) != 0, (m & 2) != 0, (m & 4) != 0);
    Resize(&e.origin.y, &e.size.height, oldSize.height, s.height, (m & 8) != 0, (m & 16) != 0, (m & 32) != 0);
    /* whole points: both edges go down to the pixel */
    CGFloat x = floor(e.origin.x + 1e-6), y = floor(e.origin.y + 1e-6);
    CGRect r = CGRectMake(x, y, floor(CGRectGetMaxX(e) + 1e-6) - x, floor(CGRectGetMaxY(e) + 1e-6) - y);
    if (!(m & 3)) r.size.width = e.size.width;
    if (!(m & 24)) r.size.height = e.size.height;
    [self setFrame:r];
    _exactFrame = e; _givenFrame = _frame;
}

- (void)setBounds:(CGRect)boundsRect   /* evidence: 0x184f1... setBounds: (stage2 internals) */
{
    _bounds = _NSViewValidateRect(boundsRect);
}

/* -[NSView isFlipped]  — evidence: 0x184f14290  (return (_vFlags >> 11) & 1) */
- (BOOL)isFlipped
{
    return (_vFlags >> 11) & 1u;
}

#pragma mark - Hierarchy

- (NSView *)nextKeyView { return _nextKeyView; }
- (NSView *)previousKeyView { return _previousKeyView; }
- (void)setNextKeyView:(NSView *)next
{
    NSView *old = _nextKeyView;
    if (old && old->_previousKeyView == self) old->_previousKeyView = nil;
    _nextKeyView = next;
    if (next) next->_previousKeyView = self;
}
- (BOOL)canBecomeKeyView { return [self acceptsFirstResponder]; }
- (NSView *)nextValidKeyView
{
    NSView *v = _nextKeyView;
    for (int n = 0; v && n < 10000; n++, v = v->_nextKeyView) if ([v canBecomeKeyView]) return v;
    return nil;
}
- (NSView *)previousValidKeyView
{
    NSView *v = _previousKeyView;
    for (int n = 0; v && n < 10000; n++, v = v->_previousKeyView) if ([v canBecomeKeyView]) return v;
    return nil;
}

/* -[NSView superview]  — evidence: 0x184f0fd44  (KVO dep, return _superview) */
- (NSView *)superview
{
    _NSAddKeyValueDependency(self, @"superview");
    return _superview;
}

/* -[NSView subviews]  — evidence: 0x184f17b18
 * KVO dep "subviews"; nil storage -> empty array; else a copy
 * (NSViewSubviewsReturnsInternalMutableStorage default NO). */
- (NSArray<NSView *> *)subviews
{
    _NSAddKeyValueDependency(self, @"subviews");
    if (!_subviews)
        return @[];
    return [_subviews copy];
}

/* -[NSView window]  — evidence: 0x184f12a90  (KVO dep, return _window) */
- (NSWindow *)window
{
    _NSAddKeyValueDependency(self, @"window");
    return _window;
}

/* -[NSView addSubview:]  — evidence: 0x184f0f... -> addSubview:positioned:relativeTo:
 * (NSWindowAbove, nil). Observable core below; TODO(stage2): cursor rects,
 * constraint engine, layer attach, geometry notifications. */
- (void)addSubview:(NSView *)view
{
    if (!view || view == self)
        return;
    [view removeFromSuperview];
    if (!_subviews)
        _subviews = [NSMutableArray array];
    [_subviews addObject:view];
    [view _setSuperview:self];
    [view _setWindow:_window];
    [view _openMarkDirty:[view bounds]];		/* a view that comes into a hierarchy is drawn (AppKit: the new subview and the part of the superview under it) */
    [self _openMarkDirty:[view frame]];
}

- (void)willRemoveSubview:(NSView *)subview { }

/* subviews are kept back to front: NSWindowBelow (-1) is before the other view, NSWindowAbove (1) after it; with no other
 * view, below all or above all (test/fixes_probe.m) */
- (void)addSubview:(NSView *)view positioned:(NSInteger)place relativeTo:(NSView *)other
{
    if (!view || view == self || view == other)
        return;
    [self addSubview:view];
    [_subviews removeObjectIdenticalTo:view];
    NSUInteger i = other ? [_subviews indexOfObjectIdenticalTo:other] : NSNotFound;
    if (i == NSNotFound)
        i = place < 0 ? 0 : [_subviews count];
    else if (place > 0)
        i++;
    [_subviews insertObject:view atIndex:i];
}

- (NSString *)accessibilityLabel { return objc_getAssociatedObject(self, @selector(accessibilityLabel)); }
- (void)setAccessibilityLabel:(NSString *)label { objc_setAssociatedObject(self, @selector(accessibilityLabel), label, OBJC_ASSOCIATION_COPY); }

/* the types are kept; drag events to registered views are not delivered here */
- (void)registerForDraggedTypes:(NSArray *)types
{
    NSMutableOrderedSet *set = [NSMutableOrderedSet orderedSetWithArray:[self registeredDraggedTypes]];
    [set addObjectsFromArray:types];
    objc_setAssociatedObject(self, @selector(registeredDraggedTypes), [set array], OBJC_ASSOCIATION_COPY);
}
- (void)unregisterDraggedTypes { objc_setAssociatedObject(self, @selector(registeredDraggedTypes), nil, OBJC_ASSOCIATION_COPY); }
- (NSArray *)registeredDraggedTypes { return objc_getAssociatedObject(self, @selector(registeredDraggedTypes)) ?: @[]; }

/* -[NSView removeFromSuperview]  — evidence: 0x184f364d8
 * Observable core: drop from superview's _subviews, clear _superview and the
 * window chain. TODO(stage2): window unregister (@0x188051890), cursor-rect
 * invalidation, _layoutAux flag clear, constraint teardown. */
- (void)removeFromSuperview
{
    NSView *sv = _superview;
    if (!sv)
        return;
    [sv willRemoveSubview:self];
    [sv->_subviews removeObjectIdenticalTo:self];
    _superview = nil;
    [self _setWindow:nil];
}

/* -[NSView isDescendantOf:]  — evidence: 0x184f1d238
 * self == view ? YES : [_superview isDescendantOf:view]  (nil chain -> NO). */
- (BOOL)isDescendantOf:(NSView *)view
{
    if (view == self)
        return YES;
    if (!_superview)
        return NO;
    return [_superview isDescendantOf:view];
}

#pragma mark - Hit testing

/* -[NSView hitTest:]  — evidence: 0x18504cfd4
 *   tail: [self _hitTestForContext:nil point:point preferPointOverContext:YES]
 * The _hitTestForContext: body is not decoded yet; this is the documented
 * geometric algorithm it reduces to for an ordinary view. TODO(stage2): decode
 * _hitTestForContext:point:preferPointOverContext: and match exactly. */
- (NSView *)hitTest:(CGPoint)point
{
    if (_openHidden) return nil;
    /* point arrives in the superview's coordinate space */
    if (_superview && !CGRectContainsPoint(_frame, point))
        return nil;

    CGPoint local = [self _convertPointFromSuperview:point];

    for (NSView *sub in [_subviews reverseObjectEnumerator]) {
        NSView *hit = [sub hitTest:local];
        if (hit)
            return hit;
    }
    if (CGRectContainsPoint(_bounds, local))
        return self;
    return nil;
}

#pragma mark - Window move hooks (evidence: viewDidMoveToWindow 0x184f117d4 empty)

- (void)viewWillMoveToWindow:(NSWindow *)newWindow { }
- (void)viewDidMoveToWindow { }

#pragma mark - Internal helpers

- (void)_setSuperview:(NSView *)sv { _superview = sv; }

/* Propagate a window change down the subtree, bracketing with the public hooks.
 * Mirrors AppKit's _setWindow: recursion (exact private body is stage2). */
- (void)_setWindow:(NSWindow *)window
{
    if (_window == window)
        return;
    [self viewWillMoveToWindow:window];
    _window = window;
    for (NSView *sub in _subviews)
        [sub _setWindow:window];
    [self viewDidMoveToWindow];
    if (window) [self _openMarkDirty:_bounds];		/* AppKit: a view that gets a window needs display */
}

#pragma mark - Display state (measured against Apple's: decompiled/test/display_probe.m)

- (BOOL)isHidden { return _openHidden; }
- (void)setHidden:(BOOL)hidden
{
    if (_openHidden == hidden) return;
    _openHidden = hidden;
    [_superview _openMarkDirty:_frame];
    [self _openMarkDirty:_bounds];
}
- (BOOL)isHiddenOrHasHiddenAncestor { return _openHidden || [_superview isHiddenOrHasHiddenAncestor]; }

- (BOOL)needsDisplay { return _openNeeds; }
- (void)_openMarkDirty:(CGRect)r
{
    r = CGRectIntersection(r, _bounds);
    if (CGRectIsNull(r) || CGRectIsEmpty(r)) return;
    _openDirty = _openNeeds ? CGRectUnion(_openDirty, r) : r;
    _openNeeds = YES;
    NSWindow *w = _window;
    if (!w && [self respondsToSelector:@selector(_openWindow)]) w = [self performSelector:@selector(_openWindow)];
    if ([w respondsToSelector:@selector(_openViewDidDirty)]) [w performSelector:@selector(_openViewDidDirty)];
}
/* a view of a window ignores NO (every view is layer backed on macOS 26: the layer keeps its contents until it is drawn); a view without a window drops it */
- (void)setNeedsDisplay:(BOOL)flag
{
    if (flag) [self _openMarkDirty:_bounds];
    else if (!_window) _openNeeds = NO;
}
- (void)setNeedsDisplayInRect:(CGRect)r { [self _openMarkDirty:r]; }
- (CGRect)_openDirtyRect { return _openNeeds ? _openDirty : CGRectNull; }
- (BOOL)_openTreeNeeds { if (_openNeeds) return YES; for (NSView *s in _subviews) if ([s _openTreeNeeds]) return YES; return NO; }
- (void)_openClearDirtyTree { _openNeeds = NO; for (NSView *s in _subviews) [s _openClearDirtyTree]; }
- (void)_openSetNeedsQuiet { _openNeeds = YES; _openDirty = _bounds; }		/* the flag only, no redraw is scheduled */
- (void)_openBeginDrawing:(CGRect)r { _openDrawing = YES; _openBeing = r; }
- (void)_openEndDrawing { _openDrawing = NO; }
- (BOOL)needsToDrawRect:(CGRect)r
{
    if (_openDrawing) return CGRectIntersectsRect(_openBeing, r);
    return _openNeeds && CGRectIntersectsRect(_openDirty, r);
}
- (void)getRectsBeingDrawn:(const CGRect **)rects count:(NSInteger *)count
{
    if (rects) *rects = &_openBeing;
    if (count) *count = _openDrawing ? 1 : 0;
}

/* bounds<->frame mapping for hitTest. Full affine (bounds origin/scale/flip) is
 * stage2; this handles translation plus the flip the algorithm needs. */
- (CGPoint)_convertPointFromSuperview:(CGPoint)p
{
    CGPoint q = CGPointMake(p.x - _frame.origin.x, p.y - _frame.origin.y);
    /* a view flipped against its superview (the window, for a content view) has its y axis the other way round */
    if ((_superview || _window) && [self isFlipped] != [_superview isFlipped]) q.y = _frame.size.height - q.y;
    q.x += _bounds.origin.x;
    q.y += _bounds.origin.y;
    return q;
}

@end
