// SPDX-License-Identifier: MIT
#pragma once

#import <AppKit/NSClipView.h>
#import <Foundation/NSArray.h>

@class NSView;

typedef long long NSUserInterfaceLayoutOrientation;
enum {
    NSUserInterfaceLayoutOrientationHorizontal = 0,
    NSUserInterfaceLayoutOrientationVertical = 1
};

typedef long long NSLayoutAttribute;
enum {
    NSLayoutAttributeLeading = 5,
    NSLayoutAttributeTrailing = 6,
    NSLayoutAttributeWidth = 7,
    NSLayoutAttributeTop = 3,
    NSLayoutAttributeBottom = 4,
    NSLayoutAttributeCenterX = 9,
    NSLayoutAttributeCenterY = 10,
    NSLayoutAttributeHeight = 8,
    NSLayoutAttributeFirstBaseline = 12,
    NSLayoutAttributeLastBaseline = 13
};

typedef long long NSStackViewDistribution;
enum {
    NSStackViewDistributionGravityAreas = 0,
    NSStackViewDistributionFill = 1,
    NSStackViewDistributionFillEqually = 2,
    NSStackViewDistributionFillProportionally = 3,
    NSStackViewDistributionEqualSpacing = 4,
    NSStackViewDistributionEqualCentering = 5
};

typedef long long NSStackViewGravity;
enum {
    NSStackViewGravityTop = 1,
    NSStackViewGravityLeading = 1,
    NSStackViewGravityCenter = 2,
    NSStackViewGravityBottom = 3,
    NSStackViewGravityTrailing = 3
};

// Tahoe 26 x86-64 ivar order; NSView's reserved tail places these at 0x218.
@interface NSStackView : NSView {
@private
    id _delegate;
    long long _orientation;
    long long _alignment;
    NSEdgeInsets _edgeInsets;
    double _spacing;
    float _verticalClippingResistancePriority;
    float _horizontalClippingResistancePriority;
    float _verticalHuggingPriority;
    float _horizontalHuggingPriority;
    id _private;
    struct {
        unsigned int _inDealloc:1;
        unsigned int _detachesHiddenViews:1;
        unsigned int _baselineRelativeArrangement:1;
        unsigned int _reserved:29;
    } _flags;
}

@property (nonatomic, weak) id delegate;
@property (nonatomic) NSUserInterfaceLayoutOrientation orientation;
@property (nonatomic) NSLayoutAttribute alignment;
@property (nonatomic) NSEdgeInsets edgeInsets;
@property (nonatomic) NSStackViewDistribution distribution;
@property (nonatomic) double spacing;
@property (nonatomic, getter=isBaselineRelativeArrangement) signed char baselineRelativeArrangement;
@property (nonatomic) signed char detachesHiddenViews;
@property (nonatomic, readonly, copy) NSArray<NSView *> *arrangedSubviews;
@property (nonatomic, readonly, copy) NSArray<NSView *> *detachedViews;

- (instancetype)initWithFrame:(NSRect)frame;
+ (instancetype)stackViewWithViews:(NSArray<NSView *> *)views;
- (void)addArrangedSubview:(NSView *)subview;
- (void)insertArrangedSubview:(NSView *)subview atIndex:(long long)index;
- (void)addView:(NSView *)view inGravity:(NSStackViewGravity)gravity;
- (void)insertView:(NSView *)view atIndex:(unsigned long long)index
         inGravity:(NSStackViewGravity)gravity;
- (NSArray<NSView *> *)viewsInGravity:(NSStackViewGravity)gravity;
- (void)setViews:(NSArray<NSView *> *)views inGravity:(NSStackViewGravity)gravity;
- (void)setCustomSpacing:(double)spacing afterView:(NSView *)view;
- (double)customSpacingAfterView:(NSView *)view;
- (double)effectiveSpacingAfterView:(NSView *)view;
- (float)visibilityPriorityForView:(NSView *)view;
- (void)setVisibilityPriority:(float)priority forView:(NSView *)view;
- (double)firstBaselineOffsetFromTop;
- (double)lastBaselineOffsetFromBottom;
- (void)removeArrangedSubview:(NSView *)subview;
- (void)removeView:(NSView *)view;
- (float)huggingPriorityForOrientation:(NSUserInterfaceLayoutOrientation)orientation;
- (void)setHuggingPriority:(float)priority
            forOrientation:(NSUserInterfaceLayoutOrientation)orientation;
- (float)clippingResistancePriorityForOrientation:
    (NSUserInterfaceLayoutOrientation)orientation;
- (void)setClippingResistancePriority:(float)priority
                       forOrientation:(NSUserInterfaceLayoutOrientation)orientation;
@end
