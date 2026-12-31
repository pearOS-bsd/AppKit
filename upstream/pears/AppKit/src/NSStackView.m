// SPDX-License-Identifier: MIT
#import <AppKit/NSStackView.h>
#import <Foundation/NSMutableArray.h>
#import <Foundation/NSMapTable.h>
#import <Foundation/NSKeyValueObserving.h>
#import <Foundation/NSNumber.h>
#import <Foundation/NSString.h>
#import <objc/runtime.h>
#import <objc/message.h>
#include <math.h>
#include <stdlib.h>

static char PearsStackDistributionKey;
static char PearsStackGravityMapKey;
static char PearsStackHiddenObservationContext;
static char PearsStackDetachedViewsKey;
static char PearsStackChangingAttachmentKey;
static char PearsStackCustomSpacingMapKey;
static char PearsStackVisibilityPriorityMapKey;
static char PearsStackGeneratedConstraintsKey;

@interface NSView (PearsStackLayoutDirection)
- (long long)userInterfaceLayoutDirection;
@end

static double PearsStackFiniteNonnegative(double value)
{
    return isfinite(value) && value > 0.0 ? value : 0.0;
}

static NSMapTable *PearsStackGravityMap(NSStackView *stack, BOOL create)
{
    NSMapTable *map = objc_getAssociatedObject(stack, &PearsStackGravityMapKey);
    if (map == nil && create) {
        map = [NSMapTable strongToStrongObjectsMapTable];
        objc_setAssociatedObject(stack, &PearsStackGravityMapKey, map,
                                 OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    return map;
}

static NSStackViewGravity PearsStackGravityForView(NSStackView *stack,
                                                    NSView *view)
{
    NSNumber *value = [PearsStackGravityMap(stack, NO) objectForKey:view];
    NSStackViewGravity gravity = value == nil ? NSStackViewGravityCenter :
                                                  value.longLongValue;
    return gravity >= NSStackViewGravityTop && gravity <= NSStackViewGravityBottom ?
        gravity : NSStackViewGravityCenter;
}

static NSMapTable *PearsStackCustomSpacingMap(NSStackView *stack, BOOL create)
{
    NSMapTable *map = objc_getAssociatedObject(stack, &PearsStackCustomSpacingMapKey);
    if (map == nil && create) {
        map = [NSMapTable strongToStrongObjectsMapTable];
        objc_setAssociatedObject(stack, &PearsStackCustomSpacingMapKey, map,
                                 OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    return map;
}

static NSMapTable *PearsStackVisibilityPriorityMap(NSStackView *stack,
                                                    BOOL create)
{
    NSMapTable *map = objc_getAssociatedObject(stack,
                                                &PearsStackVisibilityPriorityMapKey);
    if (map == nil && create) {
        map = [NSMapTable strongToStrongObjectsMapTable];
        objc_setAssociatedObject(stack, &PearsStackVisibilityPriorityMapKey, map,
                                 OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    return map;
}

static BOOL PearsStackIsRightToLeft(NSView *view)
{
    SEL selector = @selector(userInterfaceLayoutDirection);
    if (![view respondsToSelector:selector])
        return NO;
    return [view userInterfaceLayoutDirection] == 1;
}

@interface NSStackView ()
- (void)pearsLayoutArrangedSubviews;
- (void)pearsSynchronizeDetachedViews;
- (void)pearsReattachViews:(NSArray<NSView *> *)views;
- (void)pearsUpdateGeneratedConstraints;
@end

static void PearsStackDeactivateGeneratedConstraints(NSStackView *stack)
{
    NSArray *oldConstraints = objc_getAssociatedObject(
        stack, &PearsStackGeneratedConstraintsKey);
    Class constraintClass = NSClassFromString(@"NSLayoutConstraint");
    SEL deactivate = NSSelectorFromString(@"deactivateConstraints:");
    if (oldConstraints.count != 0 && constraintClass != Nil &&
        [constraintClass respondsToSelector:deactivate])
        ((void (*)(id, SEL, id))objc_msgSend)(constraintClass, deactivate,
                                               oldConstraints);
    objc_setAssociatedObject(stack, &PearsStackGeneratedConstraintsKey, nil,
                             OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

static void PearsStackAppendConstraint(NSMutableArray *constraints,
                                       Class constraintClass, SEL make,
                                       id first, NSInteger firstAttribute,
                                       id second, NSInteger secondAttribute,
                                       double constant)
{
    id constraint = ((id (*)(id, SEL, id, NSInteger, NSInteger, id,
                             NSInteger, double, double))objc_msgSend)(
        constraintClass, make, first, firstAttribute, 0, second,
        secondAttribute, 1.0, constant);
    if (constraint != nil)
        [constraints addObject:constraint];
}

static void PearsStackSetConstraintPriority(id constraint, float priority)
{
    SEL selector = NSSelectorFromString(@"setPriority:");
    if (constraint != nil && [constraint respondsToSelector:selector])
        ((void (*)(id, SEL, float))objc_msgSend)(constraint, selector, priority);
}

@implementation NSStackView

- (instancetype)initWithFrame:(NSRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil) {
        _orientation = NSUserInterfaceLayoutOrientationHorizontal;
        _alignment = NSLayoutAttributeCenterY;
        // Match the standard Auto Layout defaults while keeping these values
        // in the ABI-measured ivars.
        _verticalHuggingPriority = 250.0f;
        _horizontalHuggingPriority = 250.0f;
        _verticalClippingResistancePriority = 750.0f;
        _horizontalClippingResistancePriority = 750.0f;
        objc_setAssociatedObject(self, &PearsStackDistributionKey,
            @(NSStackViewDistributionGravityAreas), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        _spacing = 0.0;
        _private = [[NSMutableArray alloc] init];
    }
    return self;
}

+ (instancetype)stackViewWithViews:(NSArray<NSView *> *)views
{
    NSStackView *stack = [[self alloc] initWithFrame:NSZeroRect];
    for (NSView *view in views)
        [stack addArrangedSubview:view];
    return stack;
}

- (id)delegate { return _delegate; }
- (void)setDelegate:(id)delegate { _delegate = delegate; }
- (NSUserInterfaceLayoutOrientation)orientation { return _orientation; }
- (void)setOrientation:(NSUserInterfaceLayoutOrientation)value
{
    if ((value != NSUserInterfaceLayoutOrientationHorizontal &&
         value != NSUserInterfaceLayoutOrientationVertical) ||
        _orientation == value)
        return;
    // Detached arranged views are not visited by the layout pass. Preserve
    // their natural dimensions while translating dimensions between axes.
    NSArray<NSView *> *views = [_private copy];
    for (id candidate in views) {
        if (![candidate isKindOfClass:[NSView class]])
            continue;
        NSView *view = candidate;
        if (view.superview == self)
            continue;
        NSRect frame = view.frame;
        double oldMain = _orientation == NSUserInterfaceLayoutOrientationHorizontal ?
            frame.size.width : frame.size.height;
        double oldCross = _orientation == NSUserInterfaceLayoutOrientationHorizontal ?
            frame.size.height : frame.size.width;
        if (value == NSUserInterfaceLayoutOrientationHorizontal) {
            frame.size.width = oldMain;
            frame.size.height = oldCross;
        } else {
            frame.size.width = oldCross;
            frame.size.height = oldMain;
        }
        [view setFrame:frame];
    }
    _orientation = value;
    [self setNeedsLayout:YES];
    [self pearsLayoutArrangedSubviews];
}
- (NSLayoutAttribute)alignment { return _alignment; }
- (void)setAlignment:(NSLayoutAttribute)value
{
    if (_alignment == value)
        return;
    _alignment = value;
    [self setNeedsLayout:YES];
    [self pearsLayoutArrangedSubviews];
}
- (NSEdgeInsets)edgeInsets { return _edgeInsets; }
- (void)setEdgeInsets:(NSEdgeInsets)value
{
    if (_edgeInsets.top == value.top && _edgeInsets.left == value.left &&
        _edgeInsets.bottom == value.bottom && _edgeInsets.right == value.right)
        return;
    _edgeInsets = value;
    [self setNeedsLayout:YES];
    [self pearsLayoutArrangedSubviews];
}
- (NSStackViewDistribution)distribution
{
    NSNumber *value = objc_getAssociatedObject(self, &PearsStackDistributionKey);
    return value == nil ? NSStackViewDistributionGravityAreas : value.longLongValue;
}
- (void)setDistribution:(NSStackViewDistribution)value
{
    if (value >= NSStackViewDistributionGravityAreas &&
        value <= NSStackViewDistributionEqualCentering &&
        value != self.distribution) {
        objc_setAssociatedObject(self, &PearsStackDistributionKey, @(value),
                                 OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [self setNeedsLayout:YES];
        [self pearsLayoutArrangedSubviews];
    }
}
- (double)spacing { return _spacing; }
- (void)setSpacing:(double)value
{
    double spacing = isfinite(value) ? value : 0.0;
    if (_spacing == spacing)
        return;
    _spacing = spacing;
    [self setNeedsLayout:YES];
    [self pearsLayoutArrangedSubviews];
}
- (void)setCustomSpacing:(double)value afterView:(NSView *)view
{
    if (view == nil || [_private indexOfObjectIdenticalTo:view] == NSNotFound)
        return;
    NSMapTable *map = PearsStackCustomSpacingMap(self, YES);
    // A negative (or non-finite) value clears the override and restores the
    // stack-wide spacing. Store only explicit finite, nonnegative distances.
    if (isfinite(value) && value >= 0.0)
        [map setObject:@(value) forKey:view];
    else
        [map removeObjectForKey:view];
    [self pearsLayoutArrangedSubviews];
}
- (double)customSpacingAfterView:(NSView *)view
{
    NSNumber *value = [PearsStackCustomSpacingMap(self, NO) objectForKey:view];
    return value == nil ? -1.0 : value.doubleValue;
}
- (double)effectiveSpacingAfterView:(NSView *)view
{
    double custom = [self customSpacingAfterView:view];
    return custom < 0.0 ? self.spacing : custom;
}
- (float)visibilityPriorityForView:(NSView *)view
{
    if (view == nil || [_private indexOfObjectIdenticalTo:view] == NSNotFound)
        return 0.0f;
    NSNumber *priority = [PearsStackVisibilityPriorityMap(self, NO)
        objectForKey:view];
    return priority == nil ? 500.0f : priority.floatValue;
}
- (void)setVisibilityPriority:(float)priority forView:(NSView *)view
{
    if (view == nil || [_private indexOfObjectIdenticalTo:view] == NSNotFound ||
        !isfinite(priority))
        return;
    [PearsStackVisibilityPriorityMap(self, YES) setObject:@(priority)
                                                     forKey:view];
    [self pearsLayoutArrangedSubviews];
}
- (signed char)isBaselineRelativeArrangement
{
    return _flags._baselineRelativeArrangement;
}
- (void)setBaselineRelativeArrangement:(signed char)value
{
    if (_flags._baselineRelativeArrangement == (value != 0))
        return;
    _flags._baselineRelativeArrangement = value != 0;
    [self setNeedsLayout:YES];
    [self pearsLayoutArrangedSubviews];
}
- (signed char)detachesHiddenViews { return _flags._detachesHiddenViews; }
- (void)setDetachesHiddenViews:(signed char)value
{
    _flags._detachesHiddenViews = value != 0;
    [self pearsSynchronizeDetachedViews];
    [self pearsLayoutArrangedSubviews];
}

- (NSArray<NSView *> *)arrangedSubviews
{
    return [_private copy] ?: @[];
}

- (NSArray<NSView *> *)detachedViews
{
    return [objc_getAssociatedObject(self, &PearsStackDetachedViewsKey) copy] ?: @[];
}

- (double)firstBaselineOffsetFromTop
{
    NSArray<NSView *> *views = self.arrangedSubviews;
    for (NSView *view in views) {
        if (view.superview != self || view.isHidden)
            continue;
        SEL selector = @selector(firstBaselineOffsetFromTop);
        if ([view respondsToSelector:selector]) {
            double (*implementation)(id, SEL) =
                (double (*)(id, SEL))[view methodForSelector:selector];
            double baseline = view.frame.origin.y + implementation(view, selector);
            return fmax(0.0, self.isFlipped ?
                baseline - self.bounds.origin.y : NSMaxY(self.bounds) - baseline);
        }
        return fmax(0.0, self.isFlipped ?
            NSMaxY(view.frame) - self.bounds.origin.y :
            NSMaxY(self.bounds) - view.frame.origin.y);
    }
    return 0.0;
}

- (double)lastBaselineOffsetFromBottom
{
    NSArray<NSView *> *views = self.arrangedSubviews;
    for (NSView *view in [views reverseObjectEnumerator]) {
        if (view.superview != self || view.isHidden)
            continue;
        SEL selector = @selector(lastBaselineOffsetFromBottom);
        if ([view respondsToSelector:selector]) {
            double (*implementation)(id, SEL) =
                (double (*)(id, SEL))[view methodForSelector:selector];
            double baseline = NSMaxY(view.frame) -
                implementation(view, selector);
            return fmax(0.0, self.isFlipped ?
                NSMaxY(self.bounds) - baseline : baseline - self.bounds.origin.y);
        }
        return fmax(0.0, self.isFlipped ?
            self.bounds.origin.y - view.frame.origin.y :
            view.frame.origin.y - self.bounds.origin.y);
    }
    return 0.0;
}

- (void)pearsSynchronizeDetachedViews
{
    NSMutableArray<NSView *> *detached =
        objc_getAssociatedObject(self, &PearsStackDetachedViewsKey);
    if (detached == nil) {
        detached = [[NSMutableArray alloc] init];
        objc_setAssociatedObject(self, &PearsStackDetachedViewsKey, detached,
                                 OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }

    NSArray<NSView *> *arranged = [_private copy];
    for (id candidate in arranged) {
        if (![candidate isKindOfClass:[NSView class]])
            continue;
        NSView *view = candidate;
        BOOL shouldDetach = self.detachesHiddenViews && view.isHidden;
        if (shouldDetach && view.superview == self) {
            [detached addObject:view];
            objc_setAssociatedObject(self, &PearsStackChangingAttachmentKey, @YES,
                                     OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            [view removeFromSuperview];
            objc_setAssociatedObject(self, &PearsStackChangingAttachmentKey, nil,
                                     OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
    }

    // A view can stop being arranged while detached through paths that do not
    // pass through the normal explicit removal API. Keep the detached snapshot
    // limited to views that still belong to this stack.
    for (NSView *view in [detached copy]) {
        if ([arranged indexOfObjectIdenticalTo:view] == NSNotFound ||
            !(self.detachesHiddenViews && view.isHidden)) {
            [self pearsReattachViews:@[view]];
        }
    }
}

- (void)pearsReattachViews:(NSArray<NSView *> *)views
{
    NSMutableArray<NSView *> *detached =
        objc_getAssociatedObject(self, &PearsStackDetachedViewsKey);
    if (detached == nil || views.count == 0)
        return;

    BOOL changed = NO;
    for (id candidate in views) {
        if (![candidate isKindOfClass:[NSView class]])
            continue;
        NSView *view = candidate;
        NSUInteger arrangedIndex = [_private indexOfObjectIdenticalTo:view];
        NSUInteger detachedIndex = [detached indexOfObjectIdenticalTo:view];
        if (detachedIndex == NSNotFound)
            continue;
        if (arrangedIndex == NSNotFound) {
            [detached removeObjectAtIndex:detachedIndex];
            continue;
        }
        if (self.detachesHiddenViews && view.isHidden)
            continue;

        [detached removeObjectAtIndex:detachedIndex];
        if (view.superview != self) {
            objc_setAssociatedObject(self, &PearsStackChangingAttachmentKey, @YES,
                                     OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            [self addSubview:view];
            objc_setAssociatedObject(self, &PearsStackChangingAttachmentKey, nil,
                                     OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        changed = YES;
    }
    if (changed)
        [self pearsLayoutArrangedSubviews];
}

- (void)addArrangedSubview:(NSView *)subview
{
    if (subview == nil || [_private indexOfObjectIdenticalTo:subview] != NSNotFound)
        return;
    [self addView:subview inGravity:NSStackViewGravityCenter];
}

- (void)insertArrangedSubview:(NSView *)subview atIndex:(long long)index
{
    if (subview == nil || subview == self)
        return;
    NSUInteger count = [_private count];
    NSUInteger requested = index < 0 ? 0 : MIN((NSUInteger)index, count);
    NSUInteger leadingCount = 0, centerCount = 0;
    for (id candidate in _private) {
        if (![candidate isKindOfClass:[NSView class]])
            continue;
        NSStackViewGravity gravity = PearsStackGravityForView(self, candidate);
        if (gravity == NSStackViewGravityLeading)
            leadingCount++;
        else if (gravity == NSStackViewGravityCenter)
            centerCount++;
    }
    NSStackViewGravity gravity = NSStackViewGravityTrailing;
    NSUInteger gravityIndex = 0;
    if (requested < leadingCount) {
        gravity = NSStackViewGravityLeading;
        gravityIndex = requested;
    } else if (requested <= leadingCount + centerCount) {
        gravity = NSStackViewGravityCenter;
        gravityIndex = requested - leadingCount;
    } else {
        gravityIndex = requested - leadingCount - centerCount;
    }
    [self insertView:subview atIndex:gravityIndex inGravity:gravity];
}

- (NSArray<NSView *> *)viewsInGravity:(NSStackViewGravity)gravity
{
    if (gravity < NSStackViewGravityTop || gravity > NSStackViewGravityBottom)
        return @[];
    NSMutableArray<NSView *> *views = [[NSMutableArray alloc] init];
    NSArray<NSView *> *detached = self.detachedViews;
    NSMapTable *gravityMap = PearsStackGravityMap(self, NO);
    for (id candidate in [_private copy]) {
        if (![candidate isKindOfClass:[NSView class]])
            continue;
        NSView *view = candidate;
        if ([gravityMap objectForKey:view] == nil ||
            PearsStackGravityForView(self, view) != gravity ||
            [detached indexOfObjectIdenticalTo:view] != NSNotFound)
            continue;
        [views addObject:view];
    }
    return [views copy];
}

- (void)addView:(NSView *)view inGravity:(NSStackViewGravity)gravity
{
    [self insertView:view atIndex:[self viewsInGravity:gravity].count
           inGravity:gravity];
}

- (void)insertView:(NSView *)view atIndex:(unsigned long long)index
         inGravity:(NSStackViewGravity)gravity
{
    if (view == nil || view == self ||
        gravity < NSStackViewGravityTop || gravity > NSStackViewGravityBottom)
        return;

    NSUInteger originalIndex = [_private indexOfObjectIdenticalTo:view];
    if (originalIndex != NSNotFound) {
        // Moving an arranged view must not leave its old gravity assignment
        // active while computing the destination area's insertion point.
        [self removeArrangedSubview:view];
    }

    NSArray<NSView *> *group = [self viewsInGravity:gravity];
    NSUInteger groupIndex = MIN((NSUInteger)index, group.count);
    NSUInteger insertionIndex = 0;
    NSUInteger seenInGroup = 0;
    BOOL inserted = NO;
    for (id candidate in _private) {
        if (![candidate isKindOfClass:[NSView class]]) {
            insertionIndex++;
            continue;
        }
        NSStackViewGravity candidateGravity =
            PearsStackGravityForView(self, candidate);
        if (candidateGravity < gravity) {
            insertionIndex++;
            continue;
        }
        if (candidateGravity > gravity)
            break;
        if (seenInGroup == groupIndex) {
            inserted = YES;
            break;
        }
        seenInGroup++;
        insertionIndex++;
    }
    if (!inserted && seenInGroup < groupIndex)
        insertionIndex = (NSUInteger)[_private count];

    if (view.superview != self)
        [self addSubview:view];
    [_private insertObject:view atIndex:MIN(insertionIndex, [_private count])];
    [PearsStackGravityMap(self, YES) setObject:@(gravity) forKey:view];
    [view addObserver:self forKeyPath:@"hidden" options:0
              context:&PearsStackHiddenObservationContext];
    [self pearsSynchronizeDetachedViews];
    [self pearsLayoutArrangedSubviews];
}

- (void)setViews:(NSArray<NSView *> *)views inGravity:(NSStackViewGravity)gravity
{
    if (gravity < NSStackViewGravityTop || gravity > NSStackViewGravityBottom)
        return;

    NSMutableArray<NSView *> *desired = [[NSMutableArray alloc] init];
    for (id candidate in views) {
        if (![candidate isKindOfClass:[NSView class]] || candidate == self ||
            [desired indexOfObjectIdenticalTo:candidate] != NSNotFound)
            continue;
        [desired addObject:candidate];
    }

    NSArray<NSView *> *existing = [self viewsInGravity:gravity];
    for (NSView *oldView in existing) {
        if ([desired indexOfObjectIdenticalTo:oldView] == NSNotFound)
            [self removeView:oldView];
    }

    // Reconcile by identity and position rather than removing/reinserting every
    // member. Besides avoiding needless hierarchy churn, this preserves hidden
    // views that are currently detached and their existing KVO registration.
    for (NSUInteger index = 0; index < desired.count; index++) {
        NSArray<NSView *> *current = [self viewsInGravity:gravity];
        if (index < current.count && current[index] == desired[index])
            continue;
        [self insertView:desired[index] atIndex:index inGravity:gravity];
    }

    [self pearsSynchronizeDetachedViews];
    [self pearsLayoutArrangedSubviews];
}

- (void)removeArrangedSubview:(NSView *)subview
{
    NSUInteger index = [_private indexOfObjectIdenticalTo:subview];
    if (index != NSNotFound) {
        [subview removeObserver:self forKeyPath:@"hidden"
                        context:&PearsStackHiddenObservationContext];
        [_private removeObjectAtIndex:index];
        [PearsStackGravityMap(self, NO) removeObjectForKey:subview];
        [PearsStackCustomSpacingMap(self, NO) removeObjectForKey:subview];
        [PearsStackVisibilityPriorityMap(self, NO) removeObjectForKey:subview];
        [objc_getAssociatedObject(self, &PearsStackDetachedViewsKey)
            removeObject:subview];
        // AppKit's removeArrangedSubview: intentionally leaves the view in the
        // hierarchy. It ceases participating in stack-managed hidden-view
        // observation and layout, but remains an ordinary subview.
        [self pearsLayoutArrangedSubviews];
    }
}

- (void)removeView:(NSView *)view
{
    [self removeArrangedSubview:view];
    [view removeFromSuperview];
}

- (float)huggingPriorityForOrientation:(NSUserInterfaceLayoutOrientation)orientation
{
    if (orientation == NSUserInterfaceLayoutOrientationVertical)
        return _verticalHuggingPriority;
    if (orientation == NSUserInterfaceLayoutOrientationHorizontal)
        return _horizontalHuggingPriority;
    return 0.0f;
}

- (void)setHuggingPriority:(float)priority
             forOrientation:(NSUserInterfaceLayoutOrientation)orientation
{
    if (!isfinite(priority) || priority < 1.0f || priority > 1000.0f)
        return;
    if (orientation == NSUserInterfaceLayoutOrientationVertical) {
        _verticalHuggingPriority = priority;
    } else if (orientation == NSUserInterfaceLayoutOrientationHorizontal) {
        _horizontalHuggingPriority = priority;
    }
    [self setNeedsLayout:YES];
    [self pearsLayoutArrangedSubviews];
}

- (float)clippingResistancePriorityForOrientation:
    (NSUserInterfaceLayoutOrientation)orientation
{
    if (orientation == NSUserInterfaceLayoutOrientationVertical)
        return _verticalClippingResistancePriority;
    if (orientation == NSUserInterfaceLayoutOrientationHorizontal)
        return _horizontalClippingResistancePriority;
    return 0.0f;
}

- (void)setClippingResistancePriority:(float)priority
                       forOrientation:(NSUserInterfaceLayoutOrientation)orientation
{
    if (!isfinite(priority) || priority < 1.0f || priority > 1000.0f)
        return;
    if (orientation == NSUserInterfaceLayoutOrientationVertical) {
        _verticalClippingResistancePriority = priority;
    } else if (orientation == NSUserInterfaceLayoutOrientationHorizontal) {
        _horizontalClippingResistancePriority = priority;
    }
    [self setNeedsLayout:YES];
    [self pearsLayoutArrangedSubviews];
}

- (void)willRemoveSubview:(NSView *)subview
{
    if ([objc_getAssociatedObject(self, &PearsStackChangingAttachmentKey) boolValue])
        return;
    // A user-driven hierarchy removal also removes arranged membership;
    // removeArrangedSubview: alone does not remove the hierarchy attachment.
    [self removeArrangedSubview:subview];
}

- (void)dealloc
{
    PearsStackDeactivateGeneratedConstraints(self);
    for (id candidate in [_private copy]) {
        if ([candidate isKindOfClass:[NSView class]])
            [(NSView *)candidate removeObserver:self forKeyPath:@"hidden"
                                        context:&PearsStackHiddenObservationContext];
    }
}

- (void)observeValueForKeyPath:(NSString *)keyPath
                      ofObject:(id)object
                        change:(NSDictionary *)change
                       context:(void *)context
{
    (void)change;
    if (context == &PearsStackHiddenObservationContext &&
        [keyPath isEqualToString:@"hidden"] &&
        [_private indexOfObjectIdenticalTo:object] != NSNotFound) {
        [self pearsSynchronizeDetachedViews];
        [self pearsLayoutArrangedSubviews];
        return;
    }
    [super observeValueForKeyPath:keyPath ofObject:object change:change
                          context:context];
}

- (void)setFrameSize:(NSSize)size
{
    [super setFrameSize:size];
    [self setNeedsUpdateConstraints:YES];
    [self pearsLayoutArrangedSubviews];
}

- (void)updateConstraints
{
    [self pearsUpdateGeneratedConstraints];
    [super updateConstraints];
}

- (void)pearsUpdateGeneratedConstraints
{
    // Drop the previous generation even when this runtime does not expose the
    // optional constraint factory. Otherwise a runtime that loses the engine
    // during initialization can retain constraints for detached views.
    PearsStackDeactivateGeneratedConstraints(self);
    Class constraintClass = NSClassFromString(@"NSLayoutConstraint");
    SEL make = NSSelectorFromString(
        @"constraintWithItem:attribute:relatedBy:toItem:attribute:multiplier:constant:");
    SEL activate = NSSelectorFromString(@"activateConstraints:");
    if (constraintClass == Nil || ![constraintClass respondsToSelector:make] ||
        ![constraintClass respondsToSelector:activate])
        return;

    NSMutableArray *constraints = [[NSMutableArray alloc] init];
    NSMutableArray<NSView *> *activeViews = [[NSMutableArray alloc] init];
    for (NSView *view in self.arrangedSubviews)
        if (view.superview == self && !(self.detachesHiddenViews && view.isHidden))
            [activeViews addObject:view];
    if (activeViews.count == 0) {
        objc_setAssociatedObject(self, &PearsStackGeneratedConstraintsKey,
                                 constraints, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        return;
    }

    BOOL horizontal = self.orientation == NSUserInterfaceLayoutOrientationHorizontal;
    NSInteger leading = horizontal ? 5 : 3;
    NSInteger trailing = horizontal ? 6 : 4;
    NSInteger crossAttribute = horizontal ? 10 : 9;
    double leadingInset = horizontal ? self.edgeInsets.left : self.edgeInsets.top;
    double trailingInset = horizontal ? self.edgeInsets.right : self.edgeInsets.bottom;
    NSStackViewDistribution distribution = self.distribution;
    double naturalExtent = leadingInset + trailingInset;
    for (NSUInteger index = 0; index < activeViews.count; index++) {
        NSSize size = activeViews[index].frame.size;
        naturalExtent += horizontal ? size.width : size.height;
        if (index + 1 < activeViews.count)
            naturalExtent += [self effectiveSpacingAfterView:activeViews[index]];
    }
    NSInteger mainAttribute = horizontal ? NSLayoutAttributeWidth :
                                           NSLayoutAttributeHeight;
    id hugging = ((id (*)(id, SEL, id, NSInteger, NSInteger, id,
                          NSInteger, double, double))objc_msgSend)(
        constraintClass, make, self, mainAttribute, -1, nil, 0, 1.0,
        naturalExtent);
    id clipping = ((id (*)(id, SEL, id, NSInteger, NSInteger, id,
                           NSInteger, double, double))objc_msgSend)(
        constraintClass, make, self, mainAttribute, 1, nil, 0, 1.0,
        naturalExtent);
    if (hugging != nil) {
        PearsStackSetConstraintPriority(hugging,
            [self huggingPriorityForOrientation:self.orientation]);
        [constraints addObject:hugging];
    }
    if (clipping != nil) {
        PearsStackSetConstraintPriority(clipping,
            [self clippingResistancePriorityForOrientation:self.orientation]);
        [constraints addObject:clipping];
    }
    if (distribution == NSStackViewDistributionGravityAreas) {
        for (NSInteger gravity = NSStackViewGravityLeading;
             gravity <= NSStackViewGravityTrailing; gravity++) {
            NSMutableArray<NSView *> *group = [[NSMutableArray alloc] init];
            for (NSView *view in activeViews)
                if (PearsStackGravityForView(self, view) == gravity)
                    [group addObject:view];
            if (group.count == 0)
                continue;
            BOOL reversed = gravity == NSStackViewGravityTrailing;
            NSInteger nearAttribute = reversed ? trailing : leading;
            NSInteger farAttribute = reversed ? leading : trailing;
            NSView *first = reversed ? group.lastObject : group.firstObject;
            PearsStackAppendConstraint(constraints, constraintClass, make,
                first, nearAttribute, self, nearAttribute,
                reversed ? -trailingInset : leadingInset);
            for (NSUInteger item = 1; item < group.count; item++) {
                NSView *previous = reversed ? group[group.count - item] :
                                              group[item - 1];
                NSView *current = reversed ? group[group.count - item - 1] :
                                             group[item];
                PearsStackAppendConstraint(constraints, constraintClass, make,
                    current, nearAttribute, previous, farAttribute,
                    horizontal ?
                        (reversed ? -[self effectiveSpacingAfterView:current] :
                                    [self effectiveSpacingAfterView:previous]) :
                        -[self effectiveSpacingAfterView:previous]);
            }
            if (gravity == NSStackViewGravityCenter) {
                NSInteger centerAttribute = horizontal ? NSLayoutAttributeCenterX :
                                                        NSLayoutAttributeCenterY;
                double groupExtent = 0.0;
                for (NSUInteger item = 0; item < group.count; item++) {
                    NSSize size = group[item].frame.size;
                    groupExtent += horizontal ? size.width : size.height;
                    if (item + 1 < group.count)
                        groupExtent += [self effectiveSpacingAfterView:group[item]];
                }
                double firstSize = horizontal ? first.frame.size.width :
                                                first.frame.size.height;
                double offset = horizontal ? (firstSize - groupExtent) * 0.5 :
                    (self.isFlipped ? -1.0 : 1.0) *
                        (groupExtent - firstSize) * 0.5;
                PearsStackAppendConstraint(constraints, constraintClass, make,
                    first, centerAttribute, self, centerAttribute, offset);
            }
        }
        for (NSView *view in activeViews) {
            NSInteger align = self.alignment;
            if ((horizontal && align != NSLayoutAttributeTop &&
                 align != NSLayoutAttributeBottom) ||
                (!horizontal && align != NSLayoutAttributeLeading &&
                 align != NSLayoutAttributeTrailing))
                align = crossAttribute;
            PearsStackAppendConstraint(constraints, constraintClass, make,
                view, align, self, align, 0.0);
        }
        if (constraints.count != 0)
            ((void (*)(id, SEL, id))objc_msgSend)(constraintClass, activate,
                                                  constraints);
        objc_setAssociatedObject(self, &PearsStackGeneratedConstraintsKey,
                                 constraints, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        return;
    }
    BOOL equalCentering = distribution == NSStackViewDistributionEqualCentering &&
        activeViews.count > 1;
    if (equalCentering) {
        NSInteger centerAttribute = horizontal ? NSLayoutAttributeCenterX :
                                                  NSLayoutAttributeCenterY;
        double available = horizontal ? self.bounds.size.width - leadingInset -
            trailingInset : self.bounds.size.height - leadingInset - trailingInset;
        double firstSize = horizontal ? activeViews.firstObject.frame.size.width :
                                       activeViews.firstObject.frame.size.height;
        double lastSize = horizontal ? activeViews.lastObject.frame.size.width :
                                      activeViews.lastObject.frame.size.height;
        double centerStep = fmax(0.0, (available - (firstSize + lastSize) * 0.5) /
            (double)(activeViews.count - 1));
        NSView *first = activeViews.firstObject;
        double firstCenterOffset = horizontal ?
            leadingInset + firstSize * 0.5 :
            (self.isFlipped ? leadingInset + firstSize * 0.5 :
             trailingInset + firstSize * 0.5);
        NSInteger containerEdge = horizontal ? leading :
            (self.isFlipped ? leading : trailing);
        PearsStackAppendConstraint(constraints, constraintClass, make, first,
            centerAttribute, self, containerEdge, firstCenterOffset);
        double centerDelta = horizontal || self.isFlipped ? centerStep :
                                                               -centerStep;
        for (NSUInteger index = 1; index < activeViews.count; index++) {
            // Neighbor center offsets are equal; constants are regenerated on
            // bounds and arranged-view changes, matching the frame fallback.
            PearsStackAppendConstraint(constraints, constraintClass, make,
                activeViews[index], centerAttribute, activeViews[index - 1],
                centerAttribute, centerDelta);
        }
        for (NSView *view in activeViews) {
            NSInteger align = self.alignment;
            if (horizontal && align != NSLayoutAttributeTop &&
                align != NSLayoutAttributeBottom)
                align = crossAttribute;
            else if (!horizontal && align != NSLayoutAttributeLeading &&
                     align != NSLayoutAttributeTrailing)
                align = crossAttribute;
            PearsStackAppendConstraint(constraints, constraintClass, make,
                view, align, self, align, 0.0);
        }
        if (constraints.count != 0)
            ((void (*)(id, SEL, id))objc_msgSend)(constraintClass, activate,
                                                  constraints);
        objc_setAssociatedObject(self, &PearsStackGeneratedConstraintsKey,
                                 constraints, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        return;
    }
    for (NSUInteger index = 0; index < activeViews.count; index++) {
        NSView *view = activeViews[index];
        NSView *other = index == 0 ? self : activeViews[index - 1];
        NSInteger firstAttribute = leading;
        NSInteger secondAttribute = index == 0 ? leading : trailing;
        double constant = index == 0 ? leadingInset :
            [self effectiveSpacingAfterView:other];
        id constraint = ((id (*)(id, SEL, id, NSInteger, NSInteger, id,
                                 NSInteger, double, double))objc_msgSend)(
            constraintClass, make, view, firstAttribute, 0, other,
            secondAttribute, 1.0, constant);
        if (constraint != nil)
            [constraints addObject:constraint];
        if (distribution == NSStackViewDistributionFillEqually && index != 0) {
            id equal = ((id (*)(id, SEL, id, NSInteger, NSInteger, id,
                                NSInteger, double, double))objc_msgSend)(
                constraintClass, make, view, horizontal ? 7 : 8, 0,
                activeViews[0], horizontal ? 7 : 8, 1.0, 0.0);
            if (equal != nil)
                [constraints addObject:equal];
        }
        NSInteger align = self.alignment;
        if (horizontal) {
            if (align != NSLayoutAttributeTop && align != NSLayoutAttributeBottom)
                align = crossAttribute;
        } else if (align != NSLayoutAttributeLeading &&
                   align != NSLayoutAttributeTrailing) {
            align = crossAttribute;
        }
        id cross = ((id (*)(id, SEL, id, NSInteger, NSInteger, id,
                            NSInteger, double, double))objc_msgSend)(
            constraintClass, make, view, align, 0, self, align, 1.0, 0.0);
        if (cross != nil)
            [constraints addObject:cross];
    }
    NSView *last = activeViews.lastObject;
    id end = ((id (*)(id, SEL, id, NSInteger, NSInteger, id,
                      NSInteger, double, double))objc_msgSend)(
        constraintClass, make, last, trailing, 0, self, trailing, 1.0,
        -trailingInset);
    if (end != nil)
        [constraints addObject:end];
    if (constraints.count != 0)
        ((void (*)(id, SEL, id))objc_msgSend)(constraintClass, activate,
                                              constraints);
    objc_setAssociatedObject(self, &PearsStackGeneratedConstraintsKey,
                             constraints, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

- (void)pearsLayoutArrangedSubviews
{
    [self setNeedsUpdateConstraints:YES];
    NSArray<NSView *> *allViews = [_private copy];
    if (allViews.count == 0)
        return;

    NSMutableArray<NSView *> *activeViews = [[NSMutableArray alloc] init];
    for (id candidate in allViews) {
        if (![candidate isKindOfClass:[NSView class]])
            continue;
        NSView *view = candidate;
        if (view.superview == self && !(self.detachesHiddenViews && view.isHidden))
            [activeViews addObject:view];
    }
    NSUInteger count = activeViews.count;
    if (count == 0)
        return;

    NSRect bounds = self.bounds;
    NSEdgeInsets insets = self.edgeInsets;
    double left = PearsStackFiniteNonnegative(insets.left);
    double right = PearsStackFiniteNonnegative(insets.right);
    double top = PearsStackFiniteNonnegative(insets.top);
    double bottom = PearsStackFiniteNonnegative(insets.bottom);
    double availableLength = self.orientation == NSUserInterfaceLayoutOrientationHorizontal ?
        fmax(0.0, bounds.size.width - left - right) :
        fmax(0.0, bounds.size.height - top - bottom);
    double crossLength = self.orientation == NSUserInterfaceLayoutOrientationHorizontal ?
        fmax(0.0, bounds.size.height - top - bottom) :
        fmax(0.0, bounds.size.width - left - right);
    double crossOrigin = self.orientation == NSUserInterfaceLayoutOrientationHorizontal ?
        bounds.origin.y + (self.isFlipped ? top : bottom) : bounds.origin.x + left;
    BOOL rightToLeft = self.orientation == NSUserInterfaceLayoutOrientationVertical &&
        PearsStackIsRightToLeft(self);

    double *lengths = calloc(count, sizeof(*lengths));
    double *crossLengths = calloc(count, sizeof(*crossLengths));
    double *gapsByView = calloc(count, sizeof(*gapsByView));
    if (lengths == NULL || crossLengths == NULL || gapsByView == NULL) {
        free(lengths);
        free(crossLengths);
        free(gapsByView);
        return;
    }

    double naturalTotal = 0.0;
    double naturalGaps = 0.0;
    for (NSUInteger index = 0; index < count; index++) {
        NSView *view = activeViews[index];
        NSSize size = view.frame.size;
        double mainSize = self.orientation == NSUserInterfaceLayoutOrientationHorizontal ?
            size.width : size.height;
        double crossSize = self.orientation == NSUserInterfaceLayoutOrientationHorizontal ?
            size.height : size.width;
        lengths[index] = PearsStackFiniteNonnegative(mainSize);
        crossLengths[index] = fmin(PearsStackFiniteNonnegative(crossSize), crossLength);
        naturalTotal += lengths[index];
        gapsByView[index] = index + 1 < count ?
            PearsStackFiniteNonnegative([self effectiveSpacingAfterView:view]) : 0.0;
        naturalGaps += gapsByView[index];
    }

    NSStackViewDistribution distribution = self.distribution;
    double gaps = (double)(count > 0 ? count - 1 : 0);
    if (distribution == NSStackViewDistributionFillEqually) {
        double equalLength = fmax(0.0, availableLength - naturalGaps) / (double)count;
        for (NSUInteger index = 0; index < count; index++)
            lengths[index] = equalLength;
    } else if (distribution == NSStackViewDistributionFillProportionally) {
        double contentLength = fmax(0.0, availableLength - naturalGaps);
        if (naturalTotal > 0.0) {
            double scale = contentLength / naturalTotal;
            for (NSUInteger index = 0; index < count; index++)
                lengths[index] *= scale;
        } else {
            double equalLength = contentLength / (double)count;
            for (NSUInteger index = 0; index < count; index++)
                lengths[index] = equalLength;
        }
    } else if (distribution == NSStackViewDistributionFill) {
        double contentLength = fmax(0.0, availableLength - naturalGaps);
        if (contentLength >= naturalTotal) {
            double extra = (contentLength - naturalTotal) / (double)count;
            for (NSUInteger index = 0; index < count; index++)
                lengths[index] += extra;
        } else if (naturalTotal > 0.0) {
            // Compress lower-visibility-priority members first. Equal
            // priorities share compression proportionally within that tier.
            NSMutableArray<NSNumber *> *order = [[NSMutableArray alloc] init];
            for (NSUInteger index = 0; index < count; index++)
                [order addObject:@(index)];
            [order sortUsingComparator:^NSComparisonResult(NSNumber *left,
                                                            NSNumber *right) {
                float a = [self visibilityPriorityForView:activeViews[left.unsignedIntegerValue]];
                float b = [self visibilityPriorityForView:activeViews[right.unsignedIntegerValue]];
                if (a < b) return NSOrderedAscending;
                if (a > b) return NSOrderedDescending;
                return [left compare:right];
            }];
            double deficit = naturalTotal - contentLength;
            NSUInteger cursorIndex = 0;
            while (cursorIndex < order.count && deficit > 0.0) {
                float priority = [self visibilityPriorityForView:
                    activeViews[order[cursorIndex].unsignedIntegerValue]];
                NSUInteger endIndex = cursorIndex;
                double tierLength = 0.0;
                while (endIndex < order.count &&
                       [self visibilityPriorityForView:
                           activeViews[order[endIndex].unsignedIntegerValue]] == priority) {
                    tierLength += lengths[order[endIndex].unsignedIntegerValue];
                    endIndex++;
                }
                double reduction = fmin(deficit, tierLength);
                if (tierLength > 0.0) {
                    double scale = (tierLength - reduction) / tierLength;
                    for (NSUInteger item = cursorIndex; item < endIndex; item++) {
                        NSUInteger index = order[item].unsignedIntegerValue;
                        lengths[index] *= scale;
                    }
                }
                deficit -= reduction;
                cursorIndex = endIndex;
            }
        } else {
            for (NSUInteger index = 0; index < count; index++)
                lengths[index] = 0.0;
        }
    } else if (distribution == NSStackViewDistributionEqualSpacing && count > 1) {
        // EqualSpacing distributes all slack evenly between adjacent views;
        // explicit per-view spacing remains a lower bound on each gap.
        double requiredGaps = naturalGaps;
        double slack = fmax(0.0, availableLength - naturalTotal - requiredGaps);
        double equalExtra = slack / gaps;
        for (NSUInteger index = 0; index + 1 < count; index++)
            gapsByView[index] += equalExtra;
    }

    double laidOutTotal = 0.0;
    for (NSUInteger index = 0; index < count; index++)
        laidOutTotal += lengths[index] + gapsByView[index];
    double usedLength = laidOutTotal;
    double extraLength = fmax(0.0, availableLength - usedLength);
    BOOL equalCentering = distribution == NSStackViewDistributionEqualCentering && count > 1;
    double centerStep = equalCentering ?
        fmax(0.0, (availableLength - (lengths[0] + lengths[count - 1]) * 0.5) / gaps) : 0.0;

    // Gravity areas place outer runs at their edges and center the center run
    // in the space between those runs, honoring each member's visibility
    // priority when the available interval is too small.
    double leadingCursor = self.orientation == NSUserInterfaceLayoutOrientationHorizontal ?
        bounds.origin.x + left : (self.isFlipped ? bounds.origin.y + top :
        NSMaxY(bounds) - top);
    double trailingCursor = self.orientation == NSUserInterfaceLayoutOrientationHorizontal ?
        NSMaxX(bounds) - right : (self.isFlipped ? NSMaxY(bounds) - bottom :
        bounds.origin.y + bottom);
    double centerExtent = 0.0;
    if (distribution == NSStackViewDistributionGravityAreas) {
        double leadingExtent = 0.0;
        double trailingExtent = 0.0;
        for (NSUInteger index = 0; index < count; index++) {
            NSStackViewGravity gravity =
                PearsStackGravityForView(self, activeViews[index]);
            if (gravity == NSStackViewGravityLeading)
                leadingExtent += lengths[index] + gapsByView[index];
            else if (gravity == NSStackViewGravityTrailing)
                trailingExtent += lengths[index] + gapsByView[index];
            else
                centerExtent += lengths[index] + gapsByView[index];
        }
        double required = leadingExtent + centerExtent + trailingExtent;
        if (required > availableLength && required > 0.0) {
            double scale = availableLength / required;
            for (NSUInteger index = 0; index < count; index++) {
                lengths[index] *= scale;
                gapsByView[index] *= scale;
            }
            centerExtent *= scale;
            leadingExtent *= scale;
            trailingExtent *= scale;
        }
        (void)leadingExtent;
        (void)trailingExtent;
    }
    double centerCursor = self.orientation == NSUserInterfaceLayoutOrientationHorizontal ?
        bounds.origin.x + left + fmax(0.0, availableLength - centerExtent) * 0.5 :
        (self.isFlipped ? bounds.origin.y + top : NSMaxY(bounds) - top) +
            (self.isFlipped ? 1.0 : -1.0) *
                fmax(0.0, availableLength - centerExtent) * 0.5;

    double cursor;
    if (self.orientation == NSUserInterfaceLayoutOrientationHorizontal) {
        cursor = bounds.origin.x + left;
        if (distribution == NSStackViewDistributionGravityAreas)
            cursor += extraLength * 0.5;
    } else if (self.isFlipped) {
        cursor = bounds.origin.y + top;
        if (distribution == NSStackViewDistributionGravityAreas)
            cursor += extraLength * 0.5;
    } else {
        cursor = NSMaxY(bounds) - top;
        if (distribution == NSStackViewDistributionGravityAreas)
            cursor -= extraLength * 0.5;
    }

    for (NSUInteger index = 0; index < count; index++) {
        NSView *view = activeViews[index];
        double mainSize = lengths[index];
        double crossSize = crossLengths[index];
        NSRect frame = view.frame;
        if (self.orientation == NSUserInterfaceLayoutOrientationHorizontal) {
            double crossOriginForView = crossOrigin;
            switch (self.alignment) {
            case NSLayoutAttributeTop:
                crossOriginForView = self.isFlipped ? crossOrigin :
                    crossOrigin + crossLength - crossSize;
                break;
            case NSLayoutAttributeBottom:
                crossOriginForView = self.isFlipped ?
                    crossOrigin + crossLength - crossSize : crossOrigin;
                break;
            case NSLayoutAttributeLeading:
                crossOriginForView = rightToLeft ?
                    crossOrigin + crossLength - crossSize : crossOrigin;
                break;
            case NSLayoutAttributeTrailing:
                crossOriginForView = rightToLeft ? crossOrigin :
                    crossOrigin + crossLength - crossSize;
                break;
            case NSLayoutAttributeCenterY:
            case NSLayoutAttributeFirstBaseline:
            case NSLayoutAttributeLastBaseline:
            default:
                crossOriginForView += (crossLength - crossSize) * 0.5;
                break;
            }
            if (distribution == NSStackViewDistributionGravityAreas) {
                NSStackViewGravity gravity = PearsStackGravityForView(self, view);
                if (gravity == NSStackViewGravityLeading) {
                    frame.origin.x = leadingCursor;
                    leadingCursor += mainSize + gapsByView[index];
                } else if (gravity == NSStackViewGravityTrailing) {
                    trailingCursor -= mainSize;
                    frame.origin.x = trailingCursor;
                    trailingCursor -= gapsByView[index];
                } else {
                    frame.origin.x = centerCursor;
                    centerCursor += mainSize + gapsByView[index];
                }
            } else if (equalCentering) {
                double firstCenter = bounds.origin.x + left + lengths[0] * 0.5;
                frame.origin.x = firstCenter + centerStep * (double)index - mainSize * 0.5;
            } else {
                frame.origin.x = cursor;
            }
            frame.origin.y = crossOriginForView;
            frame.size.width = mainSize;
            frame.size.height = crossSize;
            [view setFrame:frame];
            if (!equalCentering)
                cursor += mainSize + gapsByView[index];
            continue;
        }

        double crossOriginForView = crossOrigin;
        switch (self.alignment) {
        case NSLayoutAttributeLeading:
            crossOriginForView = rightToLeft ?
                crossOrigin + crossLength - crossSize : crossOrigin;
            break;
        case NSLayoutAttributeTrailing:
            crossOriginForView = rightToLeft ? crossOrigin :
                crossOrigin + crossLength - crossSize;
            break;
        case NSLayoutAttributeCenterX:
        default:
            crossOriginForView += (crossLength - crossSize) * 0.5;
            break;
        }
        double mainOrigin;
        if (distribution == NSStackViewDistributionGravityAreas) {
            NSStackViewGravity gravity = PearsStackGravityForView(self, view);
            double *areaCursor = gravity == NSStackViewGravityLeading ?
                &leadingCursor : (gravity == NSStackViewGravityTrailing ?
                &trailingCursor : &centerCursor);
            if (gravity == NSStackViewGravityTrailing) {
                mainOrigin = *areaCursor + (self.isFlipped ? -mainSize : 0.0);
                *areaCursor += (self.isFlipped ? -1.0 : 1.0) *
                    (mainSize + gapsByView[index]);
            } else {
                mainOrigin = self.isFlipped ? *areaCursor : *areaCursor - mainSize;
                *areaCursor += (self.isFlipped ? 1.0 : -1.0) *
                    (mainSize + gapsByView[index]);
            }
        } else if (equalCentering) {
            double firstCenter = self.isFlipped ?
                bounds.origin.y + top + lengths[0] * 0.5 : NSMaxY(bounds) - top - lengths[0] * 0.5;
            double center = firstCenter + (self.isFlipped ? 1.0 : -1.0) *
                centerStep * (double)index;
            mainOrigin = center - mainSize * 0.5;
        } else if (self.isFlipped) {
            mainOrigin = cursor;
        } else {
            mainOrigin = cursor - mainSize;
        }
        frame.origin.x = crossOriginForView;
        frame.origin.y = mainOrigin;
        frame.size.width = crossSize;
        frame.size.height = mainSize;
        [view setFrame:frame];
        if (!equalCentering)
            cursor += (self.isFlipped ? 1.0 : -1.0) *
                (mainSize + gapsByView[index]);
    }

    free(lengths);
    free(crossLengths);
    free(gapsByView);
    [self setNeedsDisplay:YES];
}

@end
