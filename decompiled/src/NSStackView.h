// SPDX-License-Identifier: MIT
/* NSStackView.h — from pears (upstream/pears, MIT). Modified for pearOS: Apple's values of the constants
 * (distribution gravity areas is -1, not 0), no ivars in the header. */
#import "NSView.h"
#import "NSTitlebarAccessoryViewController.h"		/* NSLayoutAttribute */

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, NSUserInterfaceLayoutOrientation) {
    NSUserInterfaceLayoutOrientationHorizontal = 0,
    NSUserInterfaceLayoutOrientationVertical = 1,
};
typedef NS_ENUM(NSInteger, NSStackViewDistribution) {
    NSStackViewDistributionGravityAreas = -1,
    NSStackViewDistributionFill = 0,
    NSStackViewDistributionFillEqually = 1,
    NSStackViewDistributionFillProportionally = 2,
    NSStackViewDistributionEqualSpacing = 3,
    NSStackViewDistributionEqualCentering = 4,
};
typedef NS_ENUM(NSInteger, NSStackViewGravity) {
    NSStackViewGravityTop = 1, NSStackViewGravityLeading = 1, NSStackViewGravityCenter = 2,
    NSStackViewGravityBottom = 3, NSStackViewGravityTrailing = 3,
};

typedef struct { CGFloat top, left, bottom, right; } NSStackEdgeInsets;	/* the layout of NSEdgeInsets */

@interface NSStackView : NSView
+ (instancetype)stackViewWithViews:(NSArray<NSView *> *)views;
@property (nullable, weak) id delegate;
@property (nonatomic) NSUserInterfaceLayoutOrientation orientation;
@property (nonatomic) NSInteger alignment;
@property (nonatomic) NSStackEdgeInsets edgeInsets;
@property (nonatomic) NSStackViewDistribution distribution;
@property (nonatomic) CGFloat spacing;
@property (nonatomic) BOOL detachesHiddenViews;
@property (readonly, copy) NSArray<NSView *> *arrangedSubviews;
@property (readonly, copy) NSArray<NSView *> *views;
@property (readonly, copy) NSArray<NSView *> *detachedViews;
- (void)addArrangedSubview:(NSView *)view;
- (void)insertArrangedSubview:(NSView *)view atIndex:(NSInteger)index;
- (void)removeArrangedSubview:(NSView *)view;
- (void)addView:(NSView *)view inGravity:(NSStackViewGravity)gravity;
- (void)insertView:(NSView *)view atIndex:(NSUInteger)index inGravity:(NSStackViewGravity)gravity;
- (void)removeView:(NSView *)view;
- (NSArray<NSView *> *)viewsInGravity:(NSStackViewGravity)gravity;
- (void)setViews:(NSArray<NSView *> *)views inGravity:(NSStackViewGravity)gravity;
- (void)setCustomSpacing:(CGFloat)spacing afterView:(NSView *)view;
- (CGFloat)customSpacingAfterView:(NSView *)view;
- (float)visibilityPriorityForView:(NSView *)view;
- (void)setVisibilityPriority:(float)priority forView:(NSView *)view;
- (float)huggingPriorityForOrientation:(NSUserInterfaceLayoutOrientation)o;
- (void)setHuggingPriority:(float)priority forOrientation:(NSUserInterfaceLayoutOrientation)o;
- (float)clippingResistancePriorityForOrientation:(NSUserInterfaceLayoutOrientation)o;
- (void)setClippingResistancePriority:(float)priority forOrientation:(NSUserInterfaceLayoutOrientation)o;
@end

NS_ASSUME_NONNULL_END
