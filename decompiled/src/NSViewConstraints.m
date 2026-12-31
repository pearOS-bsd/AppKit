/* NSViewConstraints.m — Auto Layout of NSView.  The constraints, the anchors, the visual format and the solver are CoreAutoLayout's
 * (NSLayoutConstraint, NSISEngine); here is what AppKit adds: a view as a layout item (its variables, how an attribute of a
 * constraint is written in them) and the layout pass.  The variables and the expressions are those Apple's AppKit makes for the
 * same view (observed on macOS): MinX, MinY unrestricted, Width, Height non-negative, all relative to the superview; a vertical
 * attribute is measured downwards from the top of each ancestor.  test/constraint_probe.m compares the frames with Apple's.
 * Difference: AppKit keeps one engine per window and updates it; here an engine is made for each layout pass. */
#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import "NSView.h"
#import "NSWindow.h"
#import "NSTextField.h"
#import "NSButton.h"
#import "NSButtonCell.h"
#import "NSFont.h"
#import "NSMatrix.h"
#import "NSPopUpButton.h"
extern NSString *const NSFontAttributeName;
@interface NSString (OpenContentText)
- (CGSize)sizeWithAttributes:(NSDictionary *)attributes;
@end

typedef struct { CGFloat top, left, bottom, right; } OpenEdgeInsets;
@interface NSWindow (OpenConstraintWindow)
- (void)setContentSize:(CGSize)size;
@end
@interface NSView (OpenConstraintItem)
- (void)_openArrange;
- (OpenEdgeInsets)alignmentRectInsets;
- (CGFloat)firstBaselineOffsetFromTop;
- (CGFloat)lastBaselineOffsetFromBottom;
- (BOOL)translatesAutoresizingMaskIntoConstraints;
- (CGSize)intrinsicContentSize;
- (float)contentHuggingPriorityForOrientation:(NSInteger)o;
- (float)contentCompressionResistancePriorityForOrientation:(NSInteger)o;
@end

@interface NSObject (OpenAutoLayoutEngine)
- (void)addVariable:(id)variable coefficient:(double)coefficient;
- (double)valueForVariable:(id)variable;
- (void)incrementConstant:(double)c;
- (BOOL)optimize;
- (void)_addToEngine:(id)engine;
- (void)_removeFromEngine:(id)engine;
+ (id)variableWithDelegate:(id)delegate valueRestriction:(NSInteger)restriction shouldBeMinimized:(BOOL)minimized;
- (id)initWithLayoutItem:(id)item value:(double)value huggingPriority:(double)hugging compressionResistancePriority:(double)resistance orientation:(NSInteger)orientation;
+ (id)anchorWithItem:(id)item attribute:(NSInteger)attribute;
+ (id)constraintWithItem:(id)a attribute:(NSInteger)x relatedBy:(NSInteger)r toItem:(id)b attribute:(NSInteger)y multiplier:(double)m constant:(double)c;
- (void)setPriority:(float)priority;
- (void)setContainer:(id)view;
@end

enum { OpenMinX, OpenMinY, OpenWidth, OpenHeight };
static char kConstraints, kNoTranslate, kVariables, kEngine, kHugging, kCompression;

static CGRect Aligned(NSView *v, CGRect f)
{
    OpenEdgeInsets i = [v alignmentRectInsets];
    return CGRectMake(f.origin.x + i.left, f.origin.y + ([[v superview] isFlipped] ? i.top : i.bottom), f.size.width - i.left - i.right, f.size.height - i.top - i.bottom);
}
static CGRect Unaligned(NSView *v, CGRect r)
{
    OpenEdgeInsets i = [v alignmentRectInsets];
    return CGRectMake(r.origin.x - i.left, r.origin.y - ([[v superview] isFlipped] ? i.top : i.bottom), r.size.width + i.left + i.right, r.size.height + i.top + i.bottom);
}

static id Variable(NSView *v, int which)
{
    NSMutableDictionary *d = objc_getAssociatedObject(v, &kVariables);
    if (!d) { d = [NSMutableDictionary new]; objc_setAssociatedObject(v, &kVariables, d, OBJC_ASSOCIATION_RETAIN); }
    id x = d[@(which)];
    if (!x) { x = [objc_getClass("NSISVariable") variableWithDelegate:v valueRestriction:which >= OpenWidth ? 1 : 0 shouldBeMinimized:NO]; if (x) d[@(which)] = x; }
    return x;
}

static BOOL TreeHasConstraints(NSView *v)
{
    if ([objc_getAssociatedObject(v, &kConstraints) count]) return YES;
    for (NSView *s in [v subviews]) if (TreeHasConstraints(s)) return YES;
    return NO;
}

static void Collect(NSView *v, NSMutableArray *views)
{
    [views addObject:v];
    for (NSView *s in [v subviews]) Collect(s, views);
}

/* item.attribute = value; with anchor (a location: the same edge of anchor) item.attribute = anchor.attribute + value */
static void Require(NSMutableArray *added, id engine, NSView *item, NSInteger attribute, NSView *anchor, double value, float priority)
{
    id c = [objc_getClass("NSLayoutConstraint") constraintWithItem:item attribute:attribute relatedBy:0 toItem:anchor attribute:anchor ? attribute : 0 multiplier:1 constant:value];
    if (priority < 1000) [c setPriority:priority];
    [c setContainer:anchor ?: item];
    [c _addToEngine:engine]; [added addObject:c];
}

/* a view placed by its frame (translatesAutoresizingMaskIntoConstraints) is where its frame says, after autoresizing */
static void PinOrigin(NSMutableArray *added, id engine, NSView *v, NSView *root, CGRect frame, float priority)
{
    double top = 0, left = 0;
    for (NSView *w = v; w != root && [w superview]; w = [w superview]) {
        CGRect f = w == v ? Aligned(v, frame) : Aligned(w, [w frame]);
        top += [[w superview] isFlipped] ? f.origin.y : [[w superview] frame].size.height - f.origin.y - f.size.height;
        left += f.origin.x;
    }
    Require(added, engine, v, 1 /* left */, root, left, priority);
    Require(added, engine, v, 3 /* top */, root, top, priority);
}

/* one solution of the tree under root; fitting: the size of root is not given but kept as small as the constraints allow */
static id Solve(NSView *root, NSArray *views, BOOL fitting, NSMutableArray *added)
{
    id engine = [[objc_getClass("NSISEngine") alloc] init];
    if (!engine) return nil;
    for (NSView *v in views) {
        objc_setAssociatedObject(v, &kEngine, engine, OBJC_ASSOCIATION_RETAIN);
        objc_setAssociatedObject(v, &kVariables, nil, OBJC_ASSOCIATION_RETAIN);
    }
    @try {
        CGRect rf = [root frame];
        if (fitting) { Require(added, engine, root, 7, nil, 0, 50); Require(added, engine, root, 8, nil, 0, 50); }
        else {
            float stay = [root window] && [[root window] contentView] == root ? 500 : 1000;		/* NSLayoutPriorityWindowSizeStayPut */
            Require(added, engine, root, 7, nil, rf.size.width, stay); Require(added, engine, root, 8, nil, rf.size.height, stay);
        }
        for (NSView *v in views) {
            if (v == root) continue;
            if ([v translatesAutoresizingMaskIntoConstraints]) {
                if (fitting) continue;
                CGRect f = [v frame], al = Aligned(v, f);
                PinOrigin(added, engine, v, root, f, 1000);
                f = al;
                {		/* a size that follows the superview's (autoresizing; a tab view's item view) stays a relation, so that the constraints inside can size the containers */
                    NSView *p = [v superview];
                    NSUInteger mask = [v autoresizingMask];
                    BOOL tab = [p isKindOfClass:objc_getClass("NSTabView")];
                    CGSize ps = Aligned(p, [p frame]).size;		/* the variables are alignment rectangles */
                    BOOL w = tab || (mask & (1 | 2 | 4)) == 2, h = tab || (mask & (8 | 16 | 32)) == 16;
                    Require(added, engine, v, 7, w ? p : nil, w ? f.size.width - ps.width : MAX(f.size.width, 0), 1000);
                    Require(added, engine, v, 8, h ? p : nil, h ? f.size.height - ps.height : MAX(f.size.height, 0), 1000);
                }
                continue;
            }
            if (!fitting) {		/* what no constraint or content size determines stays where the view is (a nib's design frame) */
                CGRect f = Aligned(v, [v frame]);
                PinOrigin(added, engine, v, root, [v frame], 1);
                Require(added, engine, v, 7, nil, MAX(f.size.width, 0), 1); Require(added, engine, v, 8, nil, MAX(f.size.height, 0), 1);
            }
            CGSize s = [v respondsToSelector:@selector(intrinsicContentSize)] ? [v intrinsicContentSize] : CGSizeMake(-1, -1);
            double value[2] = { s.width, s.height };
            for (NSInteger o = 0; o < 2; o++) {
                if (value[o] < 0) continue;		/* NSViewNoIntrinsicMetric */
                id c = [[objc_getClass("NSContentSizeLayoutConstraint") alloc] initWithLayoutItem:v value:value[o] huggingPriority:[v contentHuggingPriorityForOrientation:o] compressionResistancePriority:[v contentCompressionResistancePriorityForOrientation:o] orientation:o];
                [c setContainer:v]; [c _addToEngine:engine]; if (c) [added addObject:c];
            }
        }
        for (NSView *v in views) for (id c in [objc_getAssociatedObject(v, &kConstraints) copy]) {
            [c _addToEngine:engine]; [added addObject:c]; }
        [engine optimize];		/* the weak priorities are resolved now */
    } @catch (NSException *e) { fprintf(stderr, "open: layout: %s\n", [[e description] UTF8String]); }
    return engine;
}

static void Discard(id engine, NSArray *views, NSArray *added)
{
    for (id c in added) @try { [c _removeFromEngine:engine]; } @catch (NSException *e) { }
    for (NSView *v in views) objc_setAssociatedObject(v, &kEngine, nil, OBJC_ASSOCIATION_RETAIN);
}

void OpenLayoutTree(NSView *view)
{
    static int busy;
    if (busy || !view) return;
    NSView *root = view; while ([root superview]) root = [root superview];
    if (!TreeHasConstraints(root)) return;
    busy++;
    for (int pass = 0; pass < 3; pass++) {
        NSMutableArray *views = [NSMutableArray new], *added = [NSMutableArray new]; Collect(root, views);
        id engine = Solve(root, views, NO, added);
        if (!engine) break;
        BOOL moved = NO;
        NSWindow *window = [root window];
        if (window && [window contentView] == root) {		/* the window takes the size the constraints need, its top left corner stays */
            CGSize s = CGSizeMake(floor([engine valueForVariable:Variable(root, OpenWidth)] + 0.5), floor([engine valueForVariable:Variable(root, OpenHeight)] + 0.5));
            CGSize old = [root frame].size;
            if (!CGSizeEqualToSize(s, old)) {
                [window setContentSize:s];		/* not moved: the window server keeps the top left corner of a resized window */
                [root setFrameSize:s]; moved = YES;
            }
        }
        for (NSView *v in views) {		/* parents before children */
            if (v == root || [v translatesAutoresizingMaskIntoConstraints]) continue;
            CGRect f = CGRectMake([engine valueForVariable:Variable(v, OpenMinX)], [engine valueForVariable:Variable(v, OpenMinY)],
                                  [engine valueForVariable:Variable(v, OpenWidth)], [engine valueForVariable:Variable(v, OpenHeight)]);
            f = CGRectMake(floor(f.origin.x + 0.5), floor(f.origin.y + 0.5), floor(f.size.width + 0.5), floor(f.size.height + 0.5));		/* whole points */
            f = Unaligned(v, f);
            if (!CGRectEqualToRect(f, [v frame])) { [v setFrame:f]; moved = YES; [v setNeedsDisplay:YES]; }
        }
        Discard(engine, views, added);
        if (!moved) break;
    }
    NSMutableArray *all = [NSMutableArray new]; Collect(root, all);		/* views that place their subviews themselves (NSStackView) */
    for (NSView *v in all) if ([v respondsToSelector:@selector(_openArrange)]) [(id)v _openArrange];
    busy--;
}

@implementation NSView (OpenConstraints)
- (BOOL)translatesAutoresizingMaskIntoConstraints { return ![objc_getAssociatedObject(self, &kNoTranslate) boolValue]; }
- (void)setTranslatesAutoresizingMaskIntoConstraints:(BOOL)flag { objc_setAssociatedObject(self, &kNoTranslate, @(!flag), OBJC_ASSOCIATION_RETAIN); }
+ (BOOL)requiresConstraintBasedLayout { return NO; }

- (NSArray *)constraints { return [objc_getAssociatedObject(self, &kConstraints) copy] ?: @[]; }
- (void)nsli_addConstraint:(id)c
{
    NSMutableArray *a = objc_getAssociatedObject(self, &kConstraints);
    if (!a) { a = [NSMutableArray new]; objc_setAssociatedObject(self, &kConstraints, a, OBJC_ASSOCIATION_RETAIN); }
    if (c && [a indexOfObjectIdenticalTo:c] == NSNotFound) [a addObject:c];
    [c setContainer:self];
}
- (void)nsli_addConstraint:(id)c mutuallyExclusiveConstraints:(id *)x { [self nsli_addConstraint:c]; }
- (BOOL)nsli_removeConstraint:(id)c
{
    NSMutableArray *a = objc_getAssociatedObject(self, &kConstraints);
    if ([a indexOfObjectIdenticalTo:c] == NSNotFound) return NO;
    [c setContainer:nil];
    [a removeObjectIdenticalTo:c];
    return YES;
}
- (void)addConstraint:(id)c { [self nsli_addConstraint:c]; }
- (void)addConstraints:(NSArray *)a { for (id c in a) [self nsli_addConstraint:c]; }
- (void)removeConstraint:(id)c { [self nsli_removeConstraint:c]; }
- (void)removeConstraints:(NSArray *)a { for (id c in a) [self nsli_removeConstraint:c]; }
- (NSArray *)nsli_installedConstraints { return [self constraints]; }

/* ---- the view as a layout item ---- */
- (id)nsli_superitem { return [self superview]; }
- (id)nsli_ancestorSharedWithItem:(id)item
{
    NSView *other = [item isKindOfClass:[NSView class]] ? item : nil;
    for (NSView *a = self; a; a = [a superview]) for (NSView *b = other; b; b = [b superview]) if (a == b) return a;
    return other ? nil : self;
}
- (id)nsli_minXVariable { return Variable(self, OpenMinX); }
- (id)nsli_minYVariable { return Variable(self, OpenMinY); }
- (id)nsli_widthVariable { return Variable(self, OpenWidth); }
- (id)nsli_heightVariable { return Variable(self, OpenHeight); }
- (id)nsli_boundsWidthVariable { return Variable(self, OpenWidth); }
- (id)nsli_boundsHeightVariable { return Variable(self, OpenHeight); }
- (id)nsli_layoutEngine { return objc_getAssociatedObject(self, &kEngine); }
- (BOOL)nsli_isRTL { return NO; }
- (BOOL)nsli_isFlipped { return [self isFlipped]; }
- (BOOL)nsli_canHostIndependentVariableAnchor { return YES; }
- (BOOL)nsli_lowersExpressionRelativeToConstraintContainer { return NO; }
- (BOOL)nsli_descriptionIncludesPointer { return YES; }
- (NSString *)nsli_description { return [NSString stringWithFormat:@"%s:%p", class_getName([self class]), self]; }
- (CGSize)nsli_engineToUserScalingCoefficients { return CGSizeMake(1, 1); }
- (CGSize)nsli_engineToUserScalingCoefficientsInEngine:(id)e { return CGSizeMake(1, 1); }
- (CGSize)nsli_convertSizeToEngineSpace:(CGSize)s { return s; }
- (CGSize)nsli_convertSizeFromEngineSpace:(CGSize)s { return s; }

/* NSLayoutAttribute: 1 left, 2 right, 3 top, 4 bottom, 5 leading, 6 trailing, 7 width, 8 height, 9 centerX, 10 centerY, 11 last baseline, 12 first baseline */
- (BOOL)nsli_lowerAttribute:(int)attribute intoExpression:(id)e withCoefficient:(double)k forConstraint:(id)constraint
{
    BOOL horizontal = attribute == 1 || attribute == 2 || attribute == 5 || attribute == 6 || attribute == 9;
    if (horizontal) {
        for (NSView *v = self; v; v = [v superview]) [e addVariable:Variable(v, OpenMinX) coefficient:k];
        if (attribute == 2 || attribute == 6) [e addVariable:Variable(self, OpenWidth) coefficient:k];
        if (attribute == 9) [e addVariable:Variable(self, OpenWidth) coefficient:k * 0.5];
        return YES;
    }
    if (attribute == 7) { [e addVariable:Variable(self, OpenWidth) coefficient:k]; return YES; }
    if (attribute == 8) { [e addVariable:Variable(self, OpenHeight) coefficient:k]; return YES; }
    for (NSView *v = self; [v superview]; v = [v superview]) {		/* the top of v, measured from the top of its superview */
        if ([[v superview] isFlipped]) [e addVariable:Variable(v, OpenMinY) coefficient:k];
        else {
            [e addVariable:Variable([v superview], OpenHeight) coefficient:k];
            [e addVariable:Variable(v, OpenMinY) coefficient:-k];
            [e addVariable:Variable(v, OpenHeight) coefficient:-k];
        }
    }
    if (attribute == 12) [e incrementConstant:k * [self firstBaselineOffsetFromTop]];
    if (attribute == 11) [e incrementConstant:-k * [self lastBaselineOffsetFromBottom]];
    if (attribute == 4 || attribute == 11) [e addVariable:Variable(self, OpenHeight) coefficient:k];
    if (attribute == 10) [e addVariable:Variable(self, OpenHeight) coefficient:k * 0.5];
    return YES;		/* NO makes the constraint fail to lower */
}
- (BOOL)nsli_lowerAttribute:(int)attribute intoExpression:(id)e withCoefficient:(double)k container:(id)c { return [self nsli_lowerAttribute:attribute intoExpression:e withCoefficient:k forConstraint:nil]; }

/* the delegate of the variables */
- (void)nsis_valueOfVariable:(id)variable didChangeInEngine:(id)engine { }
- (BOOL)nsis_valueOfVariableIsUserObservable:(id)variable { return NO; }
- (NSInteger)nsis_orientationHintForVariable:(id)variable { return 0; }
- (NSString *)nsis_descriptionOfVariable:(id)variable { return [self nsli_description]; }

/* ---- anchors ---- */
#define ANCHOR(name, cls, attr) - (id)name { return [objc_getClass(cls) anchorWithItem:self attribute:attr]; }
ANCHOR(leftAnchor, "NSLayoutXAxisAnchor", 1)
ANCHOR(rightAnchor, "NSLayoutXAxisAnchor", 2)
ANCHOR(topAnchor, "NSLayoutYAxisAnchor", 3)
ANCHOR(bottomAnchor, "NSLayoutYAxisAnchor", 4)
ANCHOR(leadingAnchor, "NSLayoutXAxisAnchor", 5)
ANCHOR(trailingAnchor, "NSLayoutXAxisAnchor", 6)
ANCHOR(widthAnchor, "NSLayoutDimension", 7)
ANCHOR(heightAnchor, "NSLayoutDimension", 8)
ANCHOR(centerXAnchor, "NSLayoutXAxisAnchor", 9)
ANCHOR(centerYAnchor, "NSLayoutYAxisAnchor", 10)
ANCHOR(lastBaselineAnchor, "NSLayoutYAxisAnchor", 11)
ANCHOR(firstBaselineAnchor, "NSLayoutYAxisAnchor", 12)

- (CGSize)intrinsicContentSize { return CGSizeMake(-1, -1); }		/* NSViewNoIntrinsicMetric */
- (OpenEdgeInsets)alignmentRectInsets { return (OpenEdgeInsets){ 0, 0, 0, 0 }; }
- (CGFloat)firstBaselineOffsetFromTop { return 0; }
- (CGFloat)lastBaselineOffsetFromBottom { return 0; }

/* ---- the priorities of the content size ---- */
- (float)contentHuggingPriorityForOrientation:(NSInteger)o { return [objc_getAssociatedObject(self, &kHugging)[@(o)] ?: @250 floatValue]; }
- (float)contentCompressionResistancePriorityForOrientation:(NSInteger)o { return [objc_getAssociatedObject(self, &kCompression)[@(o)] ?: @750 floatValue]; }
static void SetPriority(NSView *v, const char *key, float p, NSInteger o)
{
    NSMutableDictionary *d = objc_getAssociatedObject(v, key);
    if (!d) { d = [NSMutableDictionary new]; objc_setAssociatedObject(v, key, d, OBJC_ASSOCIATION_RETAIN); }
    d[@(o)] = @(p);
}
- (void)setContentHuggingPriority:(float)p forOrientation:(NSInteger)o { SetPriority(self, &kHugging, p, o); }
- (void)setContentCompressionResistancePriority:(float)p forOrientation:(NSInteger)o { SetPriority(self, &kCompression, p, o); }
- (void)_openSetContentPriority:(const double *)p compression:(int)compression { SetPriority(self, compression ? &kCompression : &kHugging, p[0], 0); SetPriority(self, compression ? &kCompression : &kHugging, p[1], 1); }

/* ---- the layout pass ---- */
- (void)layoutSubtreeIfNeeded { OpenLayoutTree(self); }
- (CGSize)fittingSize
{
    NSMutableArray *views = [NSMutableArray new], *added = [NSMutableArray new]; Collect(self, views);
    id engine = Solve(self, views, YES, added);
    CGSize s = engine ? CGSizeMake([engine valueForVariable:Variable(self, OpenWidth)], [engine valueForVariable:Variable(self, OpenHeight)]) : CGSizeZero;
    if (engine) Discard(engine, views, added);
    return s;
}
@end

/* ---- the content sizes, baselines and alignment insets of the controls, as measured on macOS with the system font for the three
 * control sizes (test/constraint_probe.m): the engine places alignment rectangles; a label's frame is 2 pt wider on each side ---- */
static CGSize TextSize(NSString *s, NSFont *f)
{
    CGSize t = [s sizeWithAttributes:@{ NSFontAttributeName: f ?: [NSFont systemFontOfSize:13] }];
    return CGSizeMake(ceil(t.width), ceil(t.height));
}
static int SizeClass(NSFont *f) { double p = f ? [f pointSize] : 13; return p < 10 ? 0 : p < 12 ? 1 : 2; }		/* mini, small, regular */
static BOOL IsLabel(NSTextField *t) { return ![t isEditable] && ![t isBezeled]; }

@implementation NSTextField (OpenContentSize)
- (CGSize)intrinsicContentSize
{
    CGSize t = TextSize([self stringValue], [self font]);
    int c = SizeClass([self font]);
    if (!IsLabel(self)) return CGSizeMake(-1, (double[]){ 19, 22, 24 }[c]);
    CGFloat h = (double[]){ 11, 14, 16 }[c];
    /* a label made two lines high or more wraps: no width of its own, and it keeps that height (remembered: a layout pass changes the frame) */
    NSNumber *tall = objc_getAssociatedObject(self, @selector(intrinsicContentSize));
    if (!tall && [self frame].size.height > 0) { tall = @([self frame].size.height >= 2 * h ? [self frame].size.height : 0); objc_setAssociatedObject(self, @selector(intrinsicContentSize), tall, OBJC_ASSOCIATION_RETAIN); }
    if ([tall doubleValue] > 0) return CGSizeMake(-1, [tall doubleValue]);
    return CGSizeMake(t.width, h);
}
- (OpenEdgeInsets)alignmentRectInsets { return IsLabel(self) ? (OpenEdgeInsets){ 0, 2, 0, 2 } : (OpenEdgeInsets){ 0, 0, 0, 0 }; }
- (CGFloat)firstBaselineOffsetFromTop { int c = SizeClass([self font]); return IsLabel(self) ? (double[]){ 10, 11, 13 }[c] : (double[]){ 13, 15, 17 }[c]; }
- (CGFloat)lastBaselineOffsetFromBottom { int c = SizeClass([self font]); return IsLabel(self) ? (double[]){ 2, 3, 3 }[c] : (double[]){ 6, 7, 7 }[c]; }
@end

enum { OpenPush, OpenCheck, OpenPopUp };
static int ButtonKind(NSButton *b)
{
    if ([b isKindOfClass:objc_getClass("NSPopUpButton")]) return OpenPopUp;
    NSInteger type = [(NSButtonCell *)[b cell] _openButtonType];
    return type == NSButtonTypeSwitch || type == NSButtonTypeRadio ? OpenCheck : OpenPush;
}
@implementation NSButton (OpenContentSize)
- (CGSize)intrinsicContentSize
{
    int k = ButtonKind(self), c = SizeClass([[self cell] font]);
    NSString *title = k == OpenPopUp ? nil : [self title];
    if (k != OpenPopUp && ![title length]) return CGSizeMake(-1, -1);
    CGFloat extra = (double[3][3]){ { 16, 20, 24 }, { 16, 18, 22 }, { 32, 40, 48 } }[k][c];
    CGFloat h = (double[3][3]){ { 16, 20, 24 }, { 12, 14, 16 }, { 16, 20, 24 } }[k][c];
    if (k == OpenPopUp) {		/* wide enough for the longest item */
        CGFloat w = 0;
        for (NSString *s in [(id)self itemTitles]) w = MAX(w, TextSize(s, [[self cell] font]).width);
        return CGSizeMake(w + extra, h);
    }
    return CGSizeMake(TextSize(title, [[self cell] font]).width + extra, h);
}
- (CGFloat)firstBaselineOffsetFromTop { return (double[3][3]){ { 12, 14, 17 }, { 9.5, 11, 13 }, { 11.5, 13.5, 16.5 } }[ButtonKind(self)][SizeClass([[self cell] font])]; }
- (CGFloat)lastBaselineOffsetFromBottom { return (double[3][3]){ { 4, 6, 7 }, { 2.5, 3, 3 }, { 4.5, 6, 7 } }[ButtonKind(self)][SizeClass([[self cell] font])]; }
@end

@implementation NSMatrix (OpenContentSize)
/* a column of radio buttons: the widest title (+18), rows of 14 pt 4 pt apart for the small size */
- (CGSize)intrinsicContentSize
{
    CGFloat w = 0; NSInteger rows = [self numberOfRows], cols = [self numberOfColumns];
    int c = SizeClass([[[self cells] firstObject] font]);
    CGFloat h = (double[]){ 12, 14, 16 }[c], extra = (double[]){ 16, 18, 22 }[c];
    for (NSButtonCell *cell in [self cells]) w = MAX(w, TextSize([cell title], [cell font]).width + extra);
    if (rows < 1 || cols != 1 || !w) return [self frame].size;
    return CGSizeMake(w, rows * h + (rows - 1) * 4);
}
@end
