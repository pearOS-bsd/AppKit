/*
 * NSScrollView.m — 1:1 (core). Evidence ../evidence/scroll:
 * contentView 0x184f634dc ([self+0x890]); documentView 0x184f63004 ->
 * [[self contentView] documentView]; borderType 0x185137a54 (_sFlags bits 25-26).
 */
#import "NSScrollView.h"

enum : uint32_t { NSScrollViewBorderShift = 25, NSScrollViewBorderMask = 0x3u << 25 };

@interface NSObject (OpenScrollBars)
- (CGFloat)_openTopInset;
@end

@implementation NSScrollView {
    NSClipView *_contentView;   /* 0x890 */
    uint32_t _sFlags;           /* 0x898 (borderType bits 25-26) */
    BOOL _hasVerticalScroller;  /* shipping: packed in _sFlags (stage2) */
    BOOL _hasHorizontalScroller;
    BOOL _hasVerticalRuler, _hasHorizontalRuler;
    NSInteger _scrollerStyle;
    CGFloat _topInset;
    BOOL _noBackground;
}

/* kept and passed to the clip view (test/fixes_probe.m) */
- (BOOL)drawsBackground { return !_noBackground; }
- (void)setDrawsBackground:(BOOL)flag
{
    _noBackground = !flag;
    if ([_contentView respondsToSelector:@selector(setDrawsBackground:)]) [(id)_contentView setDrawsBackground:flag];
}

- (instancetype)initWithFrame:(CGRect)frameRect
{
    self = [super initWithFrame:frameRect];
    if (self) {
        _contentView = [[NSClipView alloc] initWithFrame:CGRectMake(0, 0,
                                        frameRect.size.width, frameRect.size.height)];
        [self addSubview:_contentView];
    }
    return self;
}

- (NSClipView *)contentView { return _contentView; }
- (void)setContentView:(NSClipView *)contentView
{
    if (contentView == _contentView) return;
    [_contentView removeFromSuperview];
    _contentView = contentView;
    if (contentView) [self addSubview:contentView];
}

/* documentView delegates to the clip view. */
- (NSView *)documentView { return _contentView.documentView; }
- (void)setDocumentView:(NSView *)documentView { _contentView.documentView = documentView; }

/* the border takes 1 point a side (line, bezel), 2 (groove); overlay scrollers lie over the content (test/layout_probe.m) */
- (CGFloat)_openBorderWidth { NSUInteger b = (NSUInteger)[self borderType]; return b == 0 ? 0 : b == 3 ? 2 : 1; }
- (void)_openTile
{
    CGFloat b = [self _openBorderWidth]; CGSize s = [self frame].size;
    /* a find bar and a ruler take the top of the clip view; the document keeps its top under it */
    CGFloat top = [self respondsToSelector:@selector(_openTopInset)] ? [self _openTopInset] : 0;
    CGRect c = CGRectMake(b, b, MAX(s.width - 2 * b, 0), MAX(s.height - 2 * b - top, 0));
    if ([self isFlipped]) c.origin.y += top;
    CGFloat delta = _topInset - top; _topInset = top;
    [_contentView setFrame:c];
    NSView *doc = [_contentView documentView];
    if (delta != 0 && doc && ![_contentView isFlipped]) { CGRect d = [doc frame]; d.origin.y += delta; [doc setFrame:d]; }
}
- (CGSize)contentSize { CGFloat b = [self _openBorderWidth]; CGSize s = [self frame].size; return CGSizeMake(MAX(s.width - 2 * b, 0), MAX(s.height - 2 * b, 0)); }
- (void)resizeSubviewsWithOldSize:(CGSize)oldSize { [self _openTile]; }
/* only the value is kept: the scrollers are drawn as overlay ones */
- (NSInteger)scrollerStyle { return _scrollerStyle; }
- (void)setScrollerStyle:(NSInteger)v { _scrollerStyle = v; }
/* no scroller objects yet (test/layout_probe.m: a scroll view made in code without scrollers has none either) */
- (id)verticalScroller { return nil; }
- (id)horizontalScroller { return nil; }
- (BOOL)hasVerticalRuler { return _hasVerticalRuler; }
- (void)setHasVerticalRuler:(BOOL)v { _hasVerticalRuler = v; }
- (BOOL)hasHorizontalRuler { return _hasHorizontalRuler; }
- (void)setHasHorizontalRuler:(BOOL)v { _hasHorizontalRuler = v; }

- (BOOL)hasVerticalScroller { return _hasVerticalScroller; }
- (void)setHasVerticalScroller:(BOOL)v { _hasVerticalScroller = v; }
- (BOOL)hasHorizontalScroller { return _hasHorizontalScroller; }
- (void)setHasHorizontalScroller:(BOOL)v { _hasHorizontalScroller = v; }

/* borderType = _sFlags bits 25-26 (0x185137a54). */
- (NSBorderType)borderType { return (NSBorderType)((_sFlags & NSScrollViewBorderMask) >> NSScrollViewBorderShift); }
- (void)setBorderType:(NSBorderType)borderType
{
    _sFlags = (_sFlags & ~NSScrollViewBorderMask) | (((uint32_t)borderType << NSScrollViewBorderShift) & NSScrollViewBorderMask);
    [self _openTile];
}

@end
