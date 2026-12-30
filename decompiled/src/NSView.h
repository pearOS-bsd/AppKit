/*
 * NSView.h — 1:1 reimplementation of AppKit's NSView (structural core).
 *
 * Class shape from the real AppKit.framework on macOS 27 (arm64e), read with
 * `ipsw dyld macho ... --objc` (../reference/NSView.h). Method logic transcribed
 * from the disassembly under ../evidence (NSView_*.txt); source addresses cited
 * in the .m. Not copied from Apple binaries.
 *
 * This first pass covers the structural core that is fully decoded: geometry
 * ivars and accessors (frame/bounds), the view hierarchy (superview/subviews/
 * window + add/remove), isFlipped, isDescendantOf:, and hitTest: geometry.
 *
 * Deliberately staged (call private helpers whose own decode is a later pass):
 *   - setFrame:/setFrameSize:/setFrameOrigin: layout-feedback loop debugger,
 *     layer geometry push (helpers @0x1880a5560/0x1880a55a0), os_unfair_lock on
 *     _vFlags, NSViewFrame/BoundsDidChangeNotification posting.
 *   - addSubview:/removeFromSuperview cursor-rect, constraint and layer wiring.
 *   - hitTest: exact _hitTestForContext:point:preferPointOverContext: path.
 * These are marked TODO(stage2) in the .m with the helper addresses.
 */
#import "NSResponder.h"
#import <CoreGraphics/CoreGraphics.h>

@class NSWindow, NSArray;

NS_ASSUME_NONNULL_BEGIN

@interface NSView : NSResponder

- (instancetype)initWithFrame:(CGRect)frameRect;

@property CGRect frame;
@property CGRect bounds;
@property (readonly) BOOL isFlipped;

@property (nullable, readonly, weak) NSView *superview;
@property (readonly, copy) NSArray<NSView *> *subviews;
@property (nullable, readonly, weak) NSWindow *window;

- (void)addSubview:(NSView *)view;
- (void)removeFromSuperview;
- (BOOL)isDescendantOf:(NSView *)view;

- (nullable NSView *)hitTest:(CGPoint)point;

- (void)viewWillMoveToWindow:(nullable NSWindow *)newWindow;
- (void)viewDidMoveToWindow;

- (void)drawRect:(CGRect)dirtyRect;
- (void)setNeedsDisplay:(BOOL)flag;
- (void)display;
- (BOOL)needsDisplay;
- (void)setNeedsDisplayInRect:(CGRect)invalidRect;
- (BOOL)needsToDrawRect:(CGRect)rect;
- (void)getRectsBeingDrawn:(const CGRect * _Nullable * _Nullable)rects count:(NSInteger *)count;
- (void)displayIfNeeded;
- (void)displayRect:(CGRect)rect;
- (void)displayIfNeededInRect:(CGRect)rect;
- (void)displayIfNeededIgnoringOpacity;
- (BOOL)canDraw;
- (void)lockFocus;
- (void)unlockFocus;
- (BOOL)lockFocusIfCanDraw;
- (void)_openMarkDirty:(CGRect)r;
- (BOOL)_openTreeNeeds;
- (void)_openClearDirtyTree;
- (void)_openSetNeedsQuiet;
- (void)_openBeginDrawing:(CGRect)r;
- (void)_openEndDrawing;
- (CGRect)_openDirtyRect;
@property NSUInteger autoresizingMask;
@property BOOL autoresizesSubviews;
@property (nullable, copy) NSString *identifier;
- (void)setFrameSize:(CGSize)size;
- (void)setFrameOrigin:(CGPoint)origin;
- (void)resizeSubviewsWithOldSize:(CGSize)oldSize;
- (void)resizeWithOldSuperviewSize:(CGSize)oldSize;
@property (nullable, weak) NSView *nextKeyView;
@property (nullable, readonly) NSView *previousKeyView;
@property (nullable, readonly) NSView *nextValidKeyView;
@property (nullable, readonly) NSView *previousValidKeyView;
@property (readonly) BOOL canBecomeKeyView;
@property (getter=isHidden) BOOL hidden;
@property (readonly) BOOL isHiddenOrHasHiddenAncestor;
@end

NS_ASSUME_NONNULL_END
