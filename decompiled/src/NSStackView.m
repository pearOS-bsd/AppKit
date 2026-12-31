// SPDX-License-Identifier: MIT
/* NSStackView.m — from pears (upstream/pears/AppKit/src/NSStackView.m, MIT).
 * Modified for pearOS, after test/stack_probe.m against Apple's AppKit:
 * - kept from pears: the arranged list with its gravity areas, custom spacing, visibility priorities, detaching;
 * - the layout is new: constraints installed when the arrangement changes (pears rebuilt them in -updateConstraints
 *   and also set frames by hand), and -_openArrange for what a linear constraint cannot say (the centred gravity
 *   area, equal spacing, equal centering);
 * - defaults as Apple's (spacing 8, gravity areas, hidden views detached, clipping resistance 1000), arranged views
 *   go to the leading area, detached views stay subviews, unset custom spacing is FLT_MAX.
 * Not done: compression when the views do not fit drops no view by visibility priority; right-to-left. */
#import "NSStackView.h"
#import <objc/runtime.h>
#import <objc/message.h>
#include <float.h>

@interface NSObject (OpenStackConstraint)
+ (id)constraintWithItem:(id)a attribute:(NSInteger)x relatedBy:(NSInteger)r toItem:(id)b attribute:(NSInteger)y multiplier:(double)m constant:(double)c;
- (void)setPriority:(float)priority;
@end
@interface NSView (OpenStackItem)
- (BOOL)translatesAutoresizingMaskIntoConstraints;
- (void)setTranslatesAutoresizingMaskIntoConstraints:(BOOL)flag;
- (CGSize)intrinsicContentSize;
- (NSArray *)constraints;
- (void)addConstraint:(id)c;
- (void)removeConstraint:(id)c;
@end

static char HiddenContext;
enum { Left = 1, Right = 2, Top = 3, Bottom = 4, Leading = 5, Trailing = 6, Width = 7, Height = 8, CenterX = 9, CenterY = 10 };

@implementation NSStackView {
    NSMutableArray<NSView *> *_arranged;	/* ordered by gravity area */
    NSMapTable *_gravity, *_custom, *_visibility;
    NSMutableArray *_installed;			/* the constraints this stack added to itself */
    __weak id _delegate;
    NSUserInterfaceLayoutOrientation _orientation;
    NSInteger _alignment;
    NSStackEdgeInsets _insets;
    NSStackViewDistribution _distribution;
    CGFloat _spacing;
    float _hugging[2], _clipping[2];
    BOOL _keepsHidden;
}

- (instancetype)initWithFrame:(CGRect)frame
{
    if ((self = [super initWithFrame:frame])) {
        _arranged = [NSMutableArray array]; _installed = [NSMutableArray array];
        _gravity = [NSMapTable strongToStrongObjectsMapTable];
        _custom = [NSMapTable strongToStrongObjectsMapTable];
        _visibility = [NSMapTable strongToStrongObjectsMapTable];
        _alignment = CenterY; _spacing = 8; _distribution = NSStackViewDistributionGravityAreas;
        _hugging[0] = _hugging[1] = 250; _clipping[0] = _clipping[1] = 1000;
    }
    return self;
}

+ (instancetype)stackViewWithViews:(NSArray<NSView *> *)views
{
    NSStackView *stack = [[self alloc] initWithFrame:CGRectZero];
    [stack setTranslatesAutoresizingMaskIntoConstraints:NO];
    for (NSView *v in views) [stack addView:v inGravity:NSStackViewGravityLeading];
    return stack;
}

- (void)dealloc { for (NSView *v in _arranged) [v removeObserver:self forKeyPath:@"hidden" context:&HiddenContext]; }

/* ---- properties ---- */
- (id)delegate { return _delegate; }
- (void)setDelegate:(id)delegate { _delegate = delegate; }
- (NSUserInterfaceLayoutOrientation)orientation { return _orientation; }
- (void)setOrientation:(NSUserInterfaceLayoutOrientation)o
{
    if (_orientation == o) return;
    _orientation = o;
    _alignment = o ? CenterX : CenterY;
    [self _openRebuild];
}
- (NSInteger)alignment { return _alignment; }
- (void)setAlignment:(NSInteger)a { _alignment = a; [self _openRebuild]; }
- (NSStackEdgeInsets)edgeInsets { return _insets; }
- (void)setEdgeInsets:(NSStackEdgeInsets)i { _insets = i; [self _openRebuild]; }
- (NSStackViewDistribution)distribution { return _distribution; }
- (void)setDistribution:(NSStackViewDistribution)d { _distribution = d; [self _openRebuild]; }
- (CGFloat)spacing { return _spacing; }
- (void)setSpacing:(CGFloat)s { _spacing = s; [self _openRebuild]; }
- (BOOL)detachesHiddenViews { return !_keepsHidden; }
- (void)setDetachesHiddenViews:(BOOL)flag { _keepsHidden = !flag; [self _openRebuild]; }
- (float)huggingPriorityForOrientation:(NSUserInterfaceLayoutOrientation)o { return _hugging[o ? 1 : 0]; }
- (void)setHuggingPriority:(float)p forOrientation:(NSUserInterfaceLayoutOrientation)o { _hugging[o ? 1 : 0] = p; [self _openRebuild]; }
- (float)clippingResistancePriorityForOrientation:(NSUserInterfaceLayoutOrientation)o { return _clipping[o ? 1 : 0]; }
- (void)setClippingResistancePriority:(float)p forOrientation:(NSUserInterfaceLayoutOrientation)o { _clipping[o ? 1 : 0] = p; [self _openRebuild]; }
- (CGFloat)customSpacingAfterView:(NSView *)view { NSNumber *n = [_custom objectForKey:view]; return n ? n.doubleValue : FLT_MAX; }
- (void)setCustomSpacing:(CGFloat)s afterView:(NSView *)view
{
    if ([_arranged indexOfObjectIdenticalTo:view] == NSNotFound) return;
    if (s == FLT_MAX) [_custom removeObjectForKey:view]; else [_custom setObject:@(s) forKey:view];
    [self _openRebuild];
}
- (float)visibilityPriorityForView:(NSView *)view { NSNumber *n = [_visibility objectForKey:view]; return n ? n.floatValue : 1000; }
- (void)setVisibilityPriority:(float)p forView:(NSView *)view
{
    if ([_arranged indexOfObjectIdenticalTo:view] != NSNotFound) [_visibility setObject:@(p) forKey:view];
}

/* ---- the arranged views ---- */
- (NSArray<NSView *> *)arrangedSubviews { return [_arranged copy]; }
- (NSArray<NSView *> *)views { return [_arranged copy]; }
- (NSArray<NSView *> *)detachedViews
{
    NSMutableArray *a = [NSMutableArray array];
    if (!_keepsHidden) for (NSView *v in _arranged) if ([v isHidden]) [a addObject:v];
    return a;
}
- (NSStackViewGravity)_openGravityOf:(NSView *)v { return [[_gravity objectForKey:v] integerValue]; }
- (NSArray<NSView *> *)viewsInGravity:(NSStackViewGravity)gravity
{
    NSMutableArray *a = [NSMutableArray array];
    for (NSView *v in _arranged) if ([self _openGravityOf:v] == gravity) [a addObject:v];
    return a;
}
- (void)insertView:(NSView *)view atIndex:(NSUInteger)index inGravity:(NSStackViewGravity)gravity
{
    if (!view || view == self || gravity < 1 || gravity > 3) return;
    if ([_arranged indexOfObjectIdenticalTo:view] != NSNotFound) [self removeArrangedSubview:view];
    NSUInteger before = 0;
    for (NSView *v in _arranged) if ([self _openGravityOf:v] < gravity) before++;
    NSUInteger at = before + MIN(index, [self viewsInGravity:gravity].count);
    [view setTranslatesAutoresizingMaskIntoConstraints:NO];
    if ([view superview] != self) [self addSubview:view];
    [_arranged insertObject:view atIndex:at];
    [_gravity setObject:@(gravity) forKey:view];
    [view addObserver:self forKeyPath:@"hidden" options:0 context:&HiddenContext];
    [self _openRebuild];
}
- (void)addView:(NSView *)view inGravity:(NSStackViewGravity)gravity { [self insertView:view atIndex:NSIntegerMax inGravity:gravity]; }
- (void)addArrangedSubview:(NSView *)view
{
    if (view && [_arranged indexOfObjectIdenticalTo:view] == NSNotFound) [self addView:view inGravity:NSStackViewGravityLeading];
}
- (void)insertArrangedSubview:(NSView *)view atIndex:(NSInteger)index
{
    NSUInteger i = MIN((NSUInteger)MAX(index, 0), _arranged.count);
    /* the area of the view now at that place; at the end, of the last view */
    NSStackViewGravity g = !_arranged.count ? NSStackViewGravityLeading : [self _openGravityOf:_arranged[MIN(i, _arranged.count - 1)]];
    NSUInteger before = 0;
    for (NSView *v in _arranged) if ([self _openGravityOf:v] < g) before++;
    [self insertView:view atIndex:i - MIN(i, before) inGravity:g];
}
- (void)setViews:(NSArray<NSView *> *)views inGravity:(NSStackViewGravity)gravity
{
    for (NSView *v in [self viewsInGravity:gravity]) if ([views indexOfObjectIdenticalTo:v] == NSNotFound) [self removeView:v];
    NSUInteger i = 0;
    for (NSView *v in views) [self insertView:v atIndex:i++ inGravity:gravity];
}
- (void)removeArrangedSubview:(NSView *)view
{
    if ([_arranged indexOfObjectIdenticalTo:view] == NSNotFound) return;	/* it stays a subview */
    [view removeObserver:self forKeyPath:@"hidden" context:&HiddenContext];
    [_arranged removeObjectIdenticalTo:view];
    [_gravity removeObjectForKey:view]; [_custom removeObjectForKey:view]; [_visibility removeObjectForKey:view];
    [self _openRebuild];
}
- (void)removeView:(NSView *)view { [self removeArrangedSubview:view]; [view removeFromSuperview]; }
- (void)willRemoveSubview:(NSView *)view { [self removeArrangedSubview:view]; }
- (void)observeValueForKeyPath:(NSString *)path ofObject:(id)object change:(NSDictionary *)change context:(void *)context
{
    if (context == &HiddenContext) [self _openRebuild];
    else [super observeValueForKeyPath:path ofObject:object change:change context:context];
}

/* ---- the layout ---- */
- (NSArray<NSView *> *)_openActive
{
    NSMutableArray *a = [NSMutableArray array];
    for (NSView *v in _arranged) if (_keepsHidden || ![v isHidden]) [a addObject:v];
    return a;
}
- (CGFloat)_openSpacingAfter:(NSView *)v { NSNumber *n = [_custom objectForKey:v]; return n ? n.doubleValue : _spacing; }

- (void)_openPin:(id)a :(NSInteger)x :(NSInteger)relation :(id)b :(NSInteger)y :(double)constant :(float)priority
{
    id c = [objc_getClass("NSLayoutConstraint") constraintWithItem:a attribute:x relatedBy:relation toItem:b attribute:y multiplier:1 constant:constant];
    if (!c) return;
    if (priority < 1000) [c setPriority:priority];
    [self addConstraint:c]; [_installed addObject:c];
}

- (void)_openRebuild
{
    for (id c in _installed) [self removeConstraint:c];
    [_installed removeAllObjects];
    NSArray<NSView *> *views = [self _openActive];
    if (!views.count) return;
    BOOL h = !_orientation, equal = _distribution == 1;
    NSInteger lead = h ? Leading : Top, trail = h ? Trailing : Bottom, size = h ? Width : Height;
    double first = h ? _insets.left : _insets.top, last = h ? _insets.right : _insets.bottom;
    float hug = _hugging[h ? 0 : 1], clip = _clipping[h ? 0 : 1];

    /* the main axis: a chain from edge to edge.  Fill distributions keep it tight; the others let the gaps grow and
     * hug the content weakly. */
    BOOL tight = _distribution >= 0 && _distribution <= 2;
    BOOL areas = _distribution == NSStackViewDistributionGravityAreas;
    NSView *head = views.firstObject, *tail = views.lastObject;
    BOOL startsLeading = !areas || [self _openGravityOf:head] == 1, endsTrailing = !areas || [self _openGravityOf:tail] == 3;
    [self _openPin:head :lead :startsLeading ? 0 : 1 :self :lead :first :startsLeading ? 1000 : clip];
    if (!startsLeading) [self _openPin:head :lead :0 :self :lead :first :hug - 1];
    [self _openPin:tail :trail :endsTrailing && tight ? 0 : -1 :self :trail :-last :clip];
    if (!tight) [self _openPin:tail :trail :0 :self :trail :-last :endsTrailing && areas && _distribution < 0 && [self _openGravityOf:tail] == 3 ? 999 : hug];
    for (NSUInteger i = 1; i < views.count; i++) {
        NSView *a = views[i - 1], *b = views[i];
        BOOL sameArea = !areas || [self _openGravityOf:a] == [self _openGravityOf:b];
        double gap = [self _openSpacingAfter:a];
        [self _openPin:b :lead :tight || (areas && sameArea) ? 0 : 1 :a :trail :gap :1000];
        if (!tight && !(areas && sameArea)) [self _openPin:b :lead :0 :a :trail :gap :hug - 1];
        if (equal) [self _openPin:b :size :0 :head :size :0 :250];	/* Apple: stronger than 200, weaker than 300 */
    }

    /* the cross axis: each view on the aligned edge or centre, the stack as large as the largest */
    NSInteger near = h ? Top : Leading, far = h ? Bottom : Trailing;
    NSInteger align = _alignment;
    for (NSView *v in views) {
        if (align == near) [self _openPin:v :near :0 :self :near :h ? _insets.top : _insets.left :1000];
        else if (align == far) [self _openPin:v :far :0 :self :far :0 :1000];
        else [self _openPin:v :h ? CenterY : CenterX :0 :self :h ? CenterY : CenterX :0 :1000];
        [self _openPin:v :near :1 :self :near :0 :_clipping[h ? 1 : 0]];
        [self _openPin:v :far :-1 :self :far :0 :_clipping[h ? 1 : 0]];
    }
    [self _openPin:self :h ? Height : Width :0 :nil :0 :0 :_hugging[h ? 1 : 0] - 1];
    [self setNeedsDisplay:YES];
}

/* after the solver: what moves views along the axis without changing their sizes */
- (void)_openArrange
{
    NSArray<NSView *> *views = [self _openActive];
    if (views.count < 2 && _distribution != NSStackViewDistributionGravityAreas) return;
    BOOL h = !_orientation;
    CGSize s = [self frame].size;
    double length = h ? s.width : s.height, first = h ? _insets.left : _insets.top, last = h ? _insets.right : _insets.bottom;
    double (^extent)(NSView *) = ^(NSView *v) { return (double)(h ? v.frame.size.width : v.frame.size.height); };
    /* place v so that it starts `at` points from the leading (or top) edge */
    void (^place)(NSView *, double) = ^(NSView *v, double at) {
        CGRect f = v.frame;
        if (h) f.origin.x = floor(at + 0.5);		/* whole points, as at scale 1: the origin rounds, not the offset from the top */
        else f.origin.y = floor(([self isFlipped] ? at : length - at - f.size.height) + 0.5);
        v.frame = f;
    };
    if (_distribution == NSStackViewDistributionGravityAreas) {
        NSMutableArray<NSView *> *middle = [NSMutableArray array];
        for (NSView *v in views) if ([self _openGravityOf:v] == 2) [middle addObject:v];
        if (!middle.count) return;
        double total = 0;
        for (NSView *v in middle) total += extent(v) + (v == middle.lastObject ? 0 : [self _openSpacingAfter:v]);
        double at = (length - total) / 2;
        for (NSView *v in middle) { place(v, at); at += extent(v) + [self _openSpacingAfter:v]; }
    } else if (_distribution == NSStackViewDistributionEqualSpacing) {
        double total = 0;
        for (NSView *v in views) total += extent(v);
        double gap = (length - first - last - total) / (views.count - 1), at = first;
        for (NSView *v in views) { place(v, at); at += extent(v) + gap; }
    } else if (_distribution == NSStackViewDistributionEqualCentering) {
        double from = first + extent(views.firstObject) / 2, to = length - last - extent(views.lastObject) / 2;
        for (NSUInteger i = 1; i + 1 < views.count; i++)
            place(views[i], from + (to - from) * i / (views.count - 1) - extent(views[i]) / 2);
    }
}
@end
