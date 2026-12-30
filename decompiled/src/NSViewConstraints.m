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
#import "NSTextField.h"
#import "NSButton.h"
#import "NSButtonCell.h"
#import "NSFont.h"
extern NSString *const NSFontAttributeName;
@interface NSString (OpenContentText)
- (CGSize)sizeWithAttributes:(NSDictionary *)attributes;
@end

@interface NSView (OpenConstraintItem)
- (BOOL)translatesAutoresizingMaskIntoConstraints;
- (CGSize)intrinsicContentSize;
- (float)contentHuggingPriorityForOrientation:(NSInteger)o;
- (float)contentCompressionResistancePriorityForOrientation:(NSInteger)o;
@end

@interface NSObject (OpenAutoLayoutEngine)
- (void)addVariable:(id)variable coefficient:(double)coefficient;
- (double)valueForVariable:(id)variable;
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
        CGRect f = w == v ? frame : [w frame];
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
        else { Require(added, engine, root, 7, nil, rf.size.width, 1000); Require(added, engine, root, 8, nil, rf.size.height, 1000); }
        for (NSView *v in views) {
            if (v == root) continue;
            if ([v translatesAutoresizingMaskIntoConstraints]) {
                if (fitting) continue;
                CGRect f = [v frame];
                PinOrigin(added, engine, v, root, f, 1000);
                Require(added, engine, v, 7, nil, MAX(f.size.width, 0), 1000); Require(added, engine, v, 8, nil, MAX(f.size.height, 0), 1000);
                continue;
            }
            if (!fitting) {		/* what no constraint or content size determines stays where the view is (a nib's design frame) */
                CGRect f = [v frame];
                PinOrigin(added, engine, v, root, f, 1);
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
        for (NSView *v in views) {		/* parents before children */
            if (v == root || [v translatesAutoresizingMaskIntoConstraints]) continue;
            CGRect f = CGRectMake([engine valueForVariable:Variable(v, OpenMinX)], [engine valueForVariable:Variable(v, OpenMinY)],
                                  [engine valueForVariable:Variable(v, OpenWidth)], [engine valueForVariable:Variable(v, OpenHeight)]);
            f = CGRectMake(floor(f.origin.x + 0.5), floor(f.origin.y + 0.5), floor(f.size.width + 0.5), floor(f.size.height + 0.5));		/* whole points */
            if (!CGRectEqualToRect(f, [v frame])) { [v setFrame:f]; moved = YES; [v setNeedsDisplay:YES]; }
        }
        Discard(engine, views, added);
        if (!moved) break;
    }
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

/* ---- the content sizes of the controls, as measured on macOS for the system font (test/constraint_probe.m): a label is its
 * text, a check box or radio button 22 pt more, a push button 24 pt more and 24 pt high; an editable field has no width ---- */
static CGSize TextSize(NSString *s, NSFont *f)
{
    CGSize t = [s sizeWithAttributes:@{ NSFontAttributeName: f ?: [NSFont systemFontOfSize:13] }];
    return CGSizeMake(ceil(t.width), ceil(t.height));
}
@implementation NSTextField (OpenContentSize)
- (CGSize)intrinsicContentSize
{
    CGSize t = TextSize([self stringValue], [self font]);
    if ([self isEditable]) return CGSizeMake(-1, t.height + 8);
    if ([self frame].size.height >= 2 * t.height) return CGSizeMake(-1, -1);		/* a wrapping label keeps its frame */
    return t;
}
@end
@implementation NSButton (OpenContentSize)
- (CGSize)intrinsicContentSize
{
    NSString *title = [self title];
    if (![title length]) return CGSizeMake(-1, -1);
    CGSize t = TextSize(title, [[self cell] font]);
    NSInteger type = [(NSButtonCell *)[self cell] _openButtonType];
    if (type == NSButtonTypeSwitch || type == NSButtonTypeRadio) return CGSizeMake(t.width + 22, t.height);
    return CGSizeMake(t.width + 24, 24);
}
@end
