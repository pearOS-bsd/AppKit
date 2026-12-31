/* OpenText.m — NSTextView on the REAL text system of the cache (UIFoundation: NSTextStorage, NSLayoutManager, NSTextContainer): layout, glyph drawing, hit testing come from there;
 * here: the selection, the caret, typing, the mouse.  The objects are kept with the view. */
#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import "NSPasteboard.h"
#import "NSColor.h"
#import "NSColorSpace.h"
#import "NSGraphicsContext.h"
#import "NSEvent.h"
#import "NSWindow.h"
#import "NSView.h"
#import "NSTextView.h"
#import "NSApplication.h"
#import "NSFont.h"
#import "OpenBackend.h"

#define SEL_(s) sel_registerName(s)
typedef id (*ID0)(id, SEL);
typedef id (*ID1)(id, SEL, id);
typedef void (*V1)(id, SEL, id);
typedef NSUInteger (*U0)(id, SEL);
typedef void (*VR)(id, SEL, NSRange, id);
typedef CGRect (*RectFn)(id, SEL, ...);
typedef CGPoint (*PtFn)(id, SEL, ...);
typedef NSRange (*RangeFn)(id, SEL, ...);

@interface OpenTV : NSObject { @public id ts, lm, tc, tlm; id typing; NSUInteger coloredLen; NSRange sel; NSUInteger anchor; CGFloat off; } @end
@implementation OpenTV @end
static char kTV;
static const CGFloat kInsetX = 5, kInsetY = 4;

static OpenTV *TV(NSTextView *v)
{
    OpenTV *o = objc_getAssociatedObject(v, &kTV);
    if (o) {
        id now = o->lm ? ((ID0)objc_msgSend)(o->lm, SEL_("textStorage")) : nil;		/* a program may give the layout manager another storage (a print view) */
        if (now) o->ts = now;
        return o;
    }
    o = [OpenTV new]; o->sel = NSMakeRange(0, 0);
    id c = [v textContainer];
    id tlm = c ? ((ID0)objc_msgSend)(c, SEL_("textLayoutManager")) : nil, lm = c ? ((ID0)objc_msgSend)(c, SEL_("layoutManager")) : nil;
    if (tlm) {			/* TextKit 2 stack of the program: layout fragments, drawn by them */
        o->tc = c; o->tlm = tlm; id cm = ((ID0)objc_msgSend)(tlm, SEL_("textContentManager"));
        o->ts = [cm respondsToSelector:SEL_("textStorage")] ? ((ID0)objc_msgSend)(cm, SEL_("textStorage")) : nil;
    } else if (lm) { o->tc = c; o->lm = lm; o->ts = ((ID0)objc_msgSend)(lm, SEL_("textStorage")); }
    if (!o->ts && !o->tlm) {		/* nothing attached: our own TextKit 1 stack on the container of the view */
        o->ts = ((ID1)objc_msgSend)(((ID0)objc_msgSend)((id)objc_getClass("NSTextStorage"), SEL_("alloc")), SEL_("initWithString:"), @"");
        o->lm = ((ID0)objc_msgSend)(((ID0)objc_msgSend)((id)objc_getClass("NSLayoutManager"), SEL_("alloc")), SEL_("init"));
        if (!c) { CGSize sz = CGSizeMake([v bounds].size.width - 2 * kInsetX, 1e7); c = ((id(*)(id, SEL, CGSize))objc_msgSend)(((ID0)objc_msgSend)((id)objc_getClass("NSTextContainer"), SEL_("alloc")), SEL_("initWithSize:"), sz); }
        o->tc = c;
        ((V1)objc_msgSend)(o->lm, SEL_("addTextContainer:"), o->tc);
        ((V1)objc_msgSend)(o->ts, SEL_("addLayoutManager:"), o->lm);
    }
    objc_setAssociatedObject(v, &kTV, o, OBJC_ASSOCIATION_RETAIN);
    return o;
}

static NSUInteger Len(OpenTV *o);
/* ---- TextKit 2 geometry: the rectangles of a range (segments), the character at a point ---- */
static id TK2Loc(OpenTV *o, NSUInteger off)
{
    id cm = ((ID0)objc_msgSend)(o->tlm, SEL_("textContentManager")); id dr = ((ID0)objc_msgSend)(cm, SEL_("documentRange"));
    return ((id(*)(id, SEL, id, NSInteger))objc_msgSend)(cm, SEL_("locationFromLocation:withOffset:"), ((ID0)objc_msgSend)(dr, SEL_("location")), (NSInteger)off);
}
static NSArray *TK2Rects(OpenTV *o, NSRange r, NSInteger type)
{
    id a = TK2Loc(o, r.location), b = TK2Loc(o, r.location + r.length); if (!a) return @[];
    id tr = r.length && b ? ((id(*)(id, SEL, id, id))objc_msgSend)(((ID0)objc_msgSend)((id)objc_getClass("NSTextRange"), SEL_("alloc")), SEL_("initWithLocation:endLocation:"), a, b)
                          : ((ID1)objc_msgSend)(((ID0)objc_msgSend)((id)objc_getClass("NSTextRange"), SEL_("alloc")), SEL_("initWithLocation:"), a);
    NSMutableArray *out = [NSMutableArray new];
    BOOL (^blk)(id, CGRect, CGFloat, id) = ^BOOL(id rng, CGRect f, CGFloat base, id tc) { [out addObject:[NSValue valueWithBytes:&f objCType:@encode(CGRect)]]; return YES; };
    ((void(*)(id, SEL, id, NSInteger, NSUInteger, id))objc_msgSend)(o->tlm, SEL_("enumerateTextSegmentsInRange:type:options:usingBlock:"), tr, type, 0, blk);
    return out;
}
static NSUInteger TK2Index(OpenTV *o, CGPoint p)
{
    id frag = ((id(*)(id, SEL, CGPoint))objc_msgSend)(o->tlm, SEL_("textLayoutFragmentForPosition:"), p); if (!frag) return Len(o);
    CGRect fr = ((RectFn)objc_msgSend_stret)(frag, SEL_("layoutFragmentFrame"));
    id range = ((ID0)objc_msgSend)(frag, SEL_("rangeInElement")), start = ((ID0)objc_msgSend)(range, SEL_("location"));
    id cm = ((ID0)objc_msgSend)(o->tlm, SEL_("textContentManager")); id dr = ((ID0)objc_msgSend)(cm, SEL_("documentRange"));
    NSInteger base = ((NSInteger(*)(id, SEL, id, id))objc_msgSend)(cm, SEL_("offsetFromLocation:toLocation:"), ((ID0)objc_msgSend)(dr, SEL_("location")), start);
    NSArray *lines = ((ID0)objc_msgSend)(frag, SEL_("textLineFragments")); NSInteger ci = 0;
    for (id lf in lines) {
        CGRect lr = ((RectFn)objc_msgSend_stret)(lf, SEL_("typographicBounds"));
        if (p.y - fr.origin.y >= lr.origin.y && p.y - fr.origin.y < lr.origin.y + lr.size.height + 0.5) { ci = ((NSInteger(*)(id, SEL, CGPoint))objc_msgSend)(lf, SEL_("characterIndexForPoint:"), CGPointMake(p.x - fr.origin.x - lr.origin.x, p.y - fr.origin.y - lr.origin.y)); if (ci < 0) ci = 0; break; }
        ci = (NSInteger)((NSRange(*)(id, SEL))objc_msgSend)(lf, SEL_("characterRange")).length;
    }
    NSInteger r = base + ci; if (r < 0) r = 0; if ((NSUInteger)r > Len(o)) r = Len(o); return (NSUInteger)r;
}
static NSUInteger Len(OpenTV *o) { return ((U0)objc_msgSend)(o->ts, SEL_("length")); }
static NSString *Str(OpenTV *o) { return ((ID0)objc_msgSend)(o->ts, SEL_("string")); }
/* paper is white: black text and no background */
static BOOL Printing(void) { return [NSClassFromString(@"NSPrintOperation") performSelector:@selector(currentOperation)] != nil; }
static NSColor *TextColorFor(NSView *v)		/* white on the dark theme; black on a window whose own background is light (a note) */
{
    if (Printing()) return [NSColor colorWithCalibratedRed:0 green:0 blue:0 alpha:1];
    id bg = [[v window] performSelector:@selector(backgroundColor)]; CGFloat r = 0, g = 0, b = 0, a = 0;
    if ([bg respondsToSelector:@selector(getRed:green:blue:alpha:)]) { [bg getRed:&r green:&g blue:&b alpha:&a]; if (a > 0.5 && 0.299 * r + 0.587 * g + 0.114 * b > 0.6) return [NSColor colorWithCalibratedRed:0.1 green:0.1 blue:0.1 alpha:1]; }
    return [NSColor colorWithCalibratedRed:1 green:1 blue:1 alpha:0.85];
}
static NSDictionary *AttrsFor(NSView *v) { return @{ NSFontAttributeName: [NSFont systemFontOfSize:13], NSForegroundColorAttributeName: TextColorFor(v) }; }

@implementation NSTextView (OpenText)
- (BOOL)isFlipped { return YES; }
- (void)_openEnsureText
{
    static __thread BOOL busy;		/* TV() reads the container itself */
    if (busy) return;
    busy = YES; TV(self); busy = NO;
}
- (BOOL)acceptsFirstResponder { return YES; }
- (NSString *)string { return Str(TV(self)); }
- (void)setString:(NSString *)s
{
    OpenTV *o = TV(self);
    id as = ((id(*)(id, SEL, id, id))objc_msgSend)(((ID0)objc_msgSend)((id)objc_getClass("NSAttributedString"), SEL_("alloc")), SEL_("initWithString:attributes:"), s ?: @"", AttrsFor(self));
    ((void(*)(id, SEL, NSRange, id))objc_msgSend)(o->ts, SEL_("replaceCharactersInRange:withAttributedString:"), NSMakeRange(0, Len(o)), as);
    o->sel = NSMakeRange(Len(o), 0); o->anchor = o->sel.location;
    [self display];
}
- (NSRange)selectedRange { return TV(self)->sel; }
- (void)setSelectedRanges:(NSArray *)r { OpenTV *o = TV(self); NSRange x = [[r firstObject] rangeValue]; o->sel = x; o->anchor = x.location; }
- (NSArray *)selectedRanges { return @[[NSValue valueWithRange:TV(self)->sel]]; }
- (id)textStorage { return TV(self)->ts; }
/* asking a TextKit 2 view for its layout manager moves it to TextKit 1, as on macOS (a program's print view does) */
- (id)layoutManager
{
    OpenTV *o = TV(self);
    if (!o->lm && o->tlm && o->tc) {
        id ts = o->ts ?: ((ID1)objc_msgSend)(((ID0)objc_msgSend)((id)objc_getClass("NSTextStorage"), SEL_("alloc")), SEL_("initWithString:"), @"");
        id lm = ((ID0)objc_msgSend)(((ID0)objc_msgSend)((id)objc_getClass("NSLayoutManager"), SEL_("alloc")), SEL_("init"));
        ((V1)objc_msgSend)(o->tlm, SEL_("setTextContainer:"), nil);
        ((V1)objc_msgSend)(lm, SEL_("addTextContainer:"), o->tc);
        ((V1)objc_msgSend)(ts, SEL_("addLayoutManager:"), lm);
        o->ts = ts; o->lm = lm; o->tlm = nil;
    }
    return o->lm;
}
- (id)textLayoutManager { return TV(self)->tlm; }
- (NSDictionary *)typingAttributes { return TV(self)->typing ?: AttrsFor(self); }
- (void)setTypingAttributes:(NSDictionary *)a { TV(self)->typing = a; }
- (void)setSelectedRange:(NSRange)r { OpenTV *o = TV(self); o->sel = r; o->anchor = r.location; [self display]; }

- (void)drawRect:(CGRect)dirty
{
    CGContextRef cg = [[NSGraphicsContext currentContext] CGContext]; if (!cg) return;
    OpenTV *o = TV(self); CGRect b = [self bounds];
    if ([self isRulerVisible] && [self respondsToSelector:NSSelectorFromString(@"updateRuler")]) [self performSelector:NSSelectorFromString(@"updateRuler")];		/* follows the selection */
    if ([self drawsBackground] && !Printing()) { id bc = [self backgroundColor]; BOOL wbg = [[[self window] performSelector:@selector(backgroundColor)] respondsToSelector:@selector(CGColor)];		/* no colour of its own over a window that has one (a note): the window shows through */
        if ([bc respondsToSelector:@selector(CGColor)]) { CGContextSetFillColorWithColor(cg, [bc CGColor]); CGContextFillRect(cg, b); } else if (!wbg) { CGContextSetRGBFillColor(cg, 23 / 255.0, 24 / 255.0, 25 / 255.0, 1); CGContextFillRect(cg, b); } }
    CGContextSaveGState(cg); CGContextClipToRect(cg, b); CGContextTranslateCTM(cg, 0, -o->off);
    CGSize sz = CGSizeMake(b.size.width - 2 * kInsetX, 1e7);
    if (!o->tlm) ((void(*)(id, SEL, CGSize))objc_msgSend)(o->tc, SEL_("setSize:"), sz);
    CGPoint org = CGPointMake(kInsetX, kInsetY);
    if (o->ts && Len(o) != o->coloredLen) {			/* text without a colour attribute (a file just read) gets the text colour of the appearance: AppKit draws it with the text view's colour */
        o->coloredLen = Len(o);
        NSColor *tc = TextColorFor(self);
        ((void(*)(id, SEL))objc_msgSend)(o->ts, SEL_("beginEditing"));
        ((void(*)(id, SEL, id, NSRange, NSUInteger, id))objc_msgSend)(o->ts, SEL_("enumerateAttribute:inRange:options:usingBlock:"), NSForegroundColorAttributeName, NSMakeRange(0, Len(o)), 0, ^(id v, NSRange r, BOOL *stop) { if (!v) ((void(*)(id, SEL, id, id, NSRange))objc_msgSend)(o->ts, SEL_("addAttribute:value:range:"), NSForegroundColorAttributeName, tc, r); });
        ((void(*)(id, SEL))objc_msgSend)(o->ts, SEL_("endEditing"));
    }
    if (o->tlm) {			/* TextKit 2: every layout fragment draws itself */
        id cm = ((ID0)objc_msgSend)(o->tlm, SEL_("textContentManager")); id dr = ((ID0)objc_msgSend)(cm, SEL_("documentRange")); id loc = ((ID0)objc_msgSend)(dr, SEL_("location"));
        CGContextTranslateCTM(cg, org.x, org.y);
        if (getenv("OPEN_DEBUG") && Len(o)) { id fg = ((id(*)(id, SEL, id, NSUInteger, NSRange *))objc_msgSend)(o->ts, SEL_("attribute:atIndex:effectiveRange:"), @"NSColor", 0, NULL); fprintf(stderr, "open: first char colour attr %s %s; textColor %s\n", fg ? class_getName([fg class]) : "none", fg ? [[fg description] UTF8String] : "", [[[NSColor performSelector:@selector(textColor)] description] UTF8String]); }
        CGFloat ink = Printing() ? 0 : 1; CGContextSetRGBFillColor(cg, ink, ink, ink, 0.85); CGContextSetRGBStrokeColor(cg, ink, ink, ink, 0.85);		/* text without a colour attribute is drawn with the fill colour of the context: the text colour of the dark appearance */
        if (!Printing() && o->sel.length) { CGContextSetRGBFillColor(cg, 63 / 255.0, 96 / 255.0, 130 / 255.0, 1); for (NSValue *v in TK2Rects(o, o->sel, 1)) { CGRect r; [v getValue:&r]; CGContextFillRect(cg, r); } }
        __block CGFloat ycur = 0;
        BOOL (^blk)(id) = ^BOOL(id frag) { CGRect fr = ((RectFn)objc_msgSend_stret)(frag, SEL_("layoutFragmentFrame")); if (getenv("OPEN_DEBUG")) { fprintf(stderr, "open: fragment %g,%g %gx%g\n", fr.origin.x, fr.origin.y, fr.size.width, fr.size.height); id el = ((ID0)objc_msgSend)(frag, SEL_("textElement")); id as = [el respondsToSelector:SEL_("attributedString")] ? ((ID0)objc_msgSend)(el, SEL_("attributedString")) : nil; if ([as length]) fprintf(stderr, "open: attrs %s\n", [[[as attributesAtIndex:0 effectiveRange:NULL] description] UTF8String]); } CGFloat y = fr.origin.y < ycur ? ycur : fr.origin.y; ((void(*)(id, SEL, CGPoint, CGContextRef))objc_msgSend)(frag, SEL_("drawAtPoint:inContext:"), CGPointMake(fr.origin.x, y), cg); ycur = y + fr.size.height; return YES; };	/* a fragment whose frame says y = 0 under an earlier one is put below it */
        ((id(*)(id, SEL, id, NSUInteger, id))objc_msgSend)(o->tlm, SEL_("enumerateTextLayoutFragmentsFromLocation:options:usingBlock:"), loc, 2 /* ensures layout */, blk);
        if (!Printing() && [[self window] firstResponder] == self && !o->sel.length) { NSArray *cr = TK2Rects(o, o->sel, 0); CGRect r = CGRectMake(0, 0, 0, 16); if ([cr count]) [cr[0] getValue:&r]; CGContextSetRGBFillColor(cg, 0.3, 0.6, 1, 1); CGContextFillRect(cg, CGRectMake(r.origin.x, r.origin.y, 1.5, r.size.height > 0 ? r.size.height : 16)); }
        CGContextRestoreGState(cg);
        return;
    }
    NSRange gr = ((RangeFn)objc_msgSend)(o->lm, SEL_("glyphRangeForTextContainer:"), o->tc);
    if (o->sel.length) {		/* the selection: one rectangle per line */
        NSUInteger n = 0;
        CGRect *rects = ((CGRect *(*)(id, SEL, NSRange, NSRange, id, NSUInteger *))objc_msgSend)(o->lm, SEL_("rectArrayForCharacterRange:withinSelectedCharacterRange:inTextContainer:rectCount:"), o->sel, NSMakeRange(NSNotFound, 0), o->tc, &n);
        CGContextSetRGBFillColor(cg, 63 / 255.0, 96 / 255.0, 130 / 255.0, 1);
        for (NSUInteger i = 0; rects && i < n; i++) CGContextFillRect(cg, CGRectOffset(rects[i], org.x, org.y));
    }
    /* on paper the automatic text colour of the dark appearance (white, put on text that had none) is black */
    NSMutableArray *light = [NSMutableArray array];
    if (Printing() && o->ts && Len(o))
        ((void(*)(id, SEL, id, NSRange, NSUInteger, id))objc_msgSend)(o->ts, SEL_("enumerateAttribute:inRange:options:usingBlock:"), NSForegroundColorAttributeName, NSMakeRange(0, Len(o)), 0, ^(id v, NSRange r, BOOL *stop) {
            NSColor *c = [v colorUsingColorSpace:[NSColorSpace sRGBColorSpace]]; CGFloat red = 0, green = 0, blue = 0, alpha = 0;
            [c getRed:&red green:&green blue:&blue alpha:&alpha];
            if (red > 0.99 && green > 0.99 && blue > 0.99 && alpha < 0.9) [light addObject:@[ v, [NSValue valueWithRange:r] ]];
        });
    for (NSArray *p in light) ((void(*)(id, SEL, id, id, NSRange))objc_msgSend)(o->ts, SEL_("addAttribute:value:range:"), NSForegroundColorAttributeName, [NSColor colorWithCalibratedRed:0 green:0 blue:0 alpha:1], [p[1] rangeValue]);
    ((void(*)(id, SEL, NSRange, CGPoint))objc_msgSend)(o->lm, SEL_("drawGlyphsForGlyphRange:atPoint:"), gr, org);
    for (NSArray *p in light) ((void(*)(id, SEL, id, id, NSRange))objc_msgSend)(o->ts, SEL_("addAttribute:value:range:"), NSForegroundColorAttributeName, p[0], [p[1] rangeValue]);
    if (!Printing() && [[self window] firstResponder] == self && !o->sel.length) {		/* the caret */
        CGRect c = [self _openCaretRect];
        CGContextSetRGBFillColor(cg, 0.3, 0.6, 1, 1); CGContextFillRect(cg, c);
    }
    CGContextRestoreGState(cg);
    CGFloat ch = [self _openContentHeight], vh = b.size.height;		/* scroller: a thin thumb on the right */
    if (ch > vh) { CGFloat th = vh * vh / ch, ty = (vh - th) * (o->off / (ch - vh)); CGContextSetRGBFillColor(cg, 1, 1, 1, 0.3); CGPathRef sp = CGPathCreateWithRoundedRect(CGRectMake(b.size.width - 8, ty + 2, 5, th - 4), 2.5, 2.5, NULL); CGContextAddPath(cg, sp); CGContextFillPath(cg); CGPathRelease(sp); }
}
- (CGFloat)_openContentHeight
{
    OpenTV *o = TV(self); if (!o->lm) return [self bounds].size.height;
    ((void(*)(id, SEL, CGSize))objc_msgSend)(o->tc, SEL_("setSize:"), CGSizeMake([self bounds].size.width - 2 * kInsetX, 1e7));
    CGRect u = ((RectFn)objc_msgSend_stret)(o->lm, SEL_("usedRectForTextContainer:"), o->tc);
    return u.size.height + 2 * kInsetY;
}
- (void)_openScrollBy:(NSNumber *)dy
{
    OpenTV *o = TV(self); CGFloat max = [self _openContentHeight] - [self bounds].size.height; if (max < 0) max = 0;
    CGFloat n = o->off - [dy doubleValue]; if (n < 0) n = 0; if (n > max) n = max;
    if (n != o->off) { o->off = n; [self display]; }
}
- (CGRect)_openCaretRect
{
    OpenTV *o = TV(self);
    if (o->tlm) { NSArray *cr = TK2Rects(o, o->sel, 0); CGRect r = CGRectMake(0, 0, 0, 16); if ([cr count]) [cr[0] getValue:&r]; return CGRectMake(r.origin.x + kInsetX, r.origin.y + kInsetY, 1.5, r.size.height > 0 ? r.size.height : 16); } NSUInteger ci = o->sel.location, len = Len(o);
    if (len == 0 || ci == 0 && len == 0) return CGRectMake(kInsetX, kInsetY, 1.5, 15);
    NSUInteger gi = ((NSUInteger(*)(id, SEL, NSUInteger))objc_msgSend)(o->lm, SEL_("glyphIndexForCharacterAtIndex:"), ci < len ? ci : len - 1);
    NSRange eff;
    CGRect lf = ((RectFn)objc_msgSend_stret)(o->lm, SEL_("lineFragmentRectForGlyphAtIndex:effectiveRange:"), gi, &eff);
    CGPoint loc = ((PtFn)objc_msgSend)(o->lm, SEL_("locationForGlyphAtIndex:"), gi);
    CGFloat x = lf.origin.x + loc.x;
    if (ci >= len) {		/* after the last character: right edge of the last glyph, or the start of a new line after a newline */
        CGRect gb = ((RectFn)objc_msgSend_stret)(o->lm, SEL_("boundingRectForGlyphRange:inTextContainer:"), NSMakeRange(gi, 1), o->tc);
        if ([Str(o) characterAtIndex:len - 1] == '\n') return CGRectMake(kInsetX, kInsetY + lf.origin.y + lf.size.height, 1.5, lf.size.height);
        x = gb.origin.x + gb.size.width;
    }
    return CGRectMake(kInsetX + x, kInsetY + lf.origin.y, 1.5, lf.size.height);
}
- (NSUInteger)_openIndexAt:(CGPoint)p
{
    OpenTV *o = TV(self); CGFloat frac = 0;
    if (o->tlm) return TK2Index(o, CGPointMake(p.x, p.y));
    CGPoint q = CGPointMake(p.x - kInsetX, p.y - kInsetY);
    return ((NSUInteger(*)(id, SEL, CGPoint, id, CGFloat *))objc_msgSend)(o->lm, SEL_("characterIndexForPoint:inTextContainer:fractionOfDistanceBetweenInsertionPoints:"), q, o->tc, &frac);
}
- (CGPoint)_openLocal:(NSEvent *)e
{
    CGPoint p = [e locationInWindow];
    for (NSView *v = self; v && v != [[self window] contentView]; v = [v superview]) { p.x -= [v frame].origin.x; p.y -= [v frame].origin.y; }
    CGRect cf = [[[self window] contentView] frame]; p.x -= cf.origin.x; p.y -= cf.origin.y;
    p.y = [self frame].size.height - p.y;			/* flipped */
    p.y += TV(self)->off;
    return p;
}
- (void)mouseDown:(NSEvent *)e
{
    [[self window] makeFirstResponder:self];
    OpenTV *o = TV(self); NSUInteger i = [self _openIndexAt:[self _openLocal:e]];
    if ([e modifierFlags] & NSEventModifierFlagShift) { NSUInteger a = o->anchor; o->sel = NSMakeRange(MIN(a, i), MAX(a, i) - MIN(a, i)); }
    else { o->anchor = i; o->sel = NSMakeRange(i, 0); }
    [self display];
}
- (void)mouseDragged:(NSEvent *)e
{
    OpenTV *o = TV(self); NSUInteger i = [self _openIndexAt:[self _openLocal:e]], a = o->anchor;
    o->sel = NSMakeRange(MIN(a, i), MAX(a, i) - MIN(a, i)); [self display];
}
/* -setFont: of a text view changes the whole text, and what is typed after (test/notes_probe.m) */
- (void)setFont:(NSFont *)font
{
    [super setFont:font];
    OpenTV *o = TV(self);
    if (!font) return;
    if (Len(o)) ((void(*)(id, SEL, id, id, NSRange))objc_msgSend)(o->ts, SEL_("addAttribute:value:range:"), NSFontAttributeName, font, NSMakeRange(0, Len(o)));
    if (o->typing) { NSMutableDictionary *t = [o->typing mutableCopy]; t[NSFontAttributeName] = font; o->typing = t; }
    [self setNeedsDisplay:YES];
}
- (void)insertText:(id)string replacementRange:(NSRange)range
{
    OpenTV *o = TV(self);
    if (range.location != NSNotFound) o->sel = range;
    [self _openReplace:[string isKindOfClass:[NSAttributedString class]] ? [string string] : string];
}
/* typed text takes the attributes of the selection's first character, or of the character before the caret (test/notes_probe.m) */
- (NSDictionary *)_openInsertAttributes
{
    OpenTV *o = TV(self);
    if (o->typing) return o->typing;
    if (!Len(o)) {
        if (![self font]) return AttrsFor(self);
        NSMutableDictionary *t = [AttrsFor(self) mutableCopy]; t[NSFontAttributeName] = [self font]; return t;
    }
    NSUInteger i = o->sel.length || !o->sel.location ? o->sel.location : o->sel.location - 1;
    return ((id(*)(id, SEL, NSUInteger, NSRange *))objc_msgSend)(o->ts, SEL_("attributesAtIndex:effectiveRange:"), MIN(i, Len(o) - 1), NULL);
}
- (void)_openReplace:(NSString *)s
{
    OpenTV *o = TV(self);
    id as = ((id(*)(id, SEL, id, id))objc_msgSend)(((ID0)objc_msgSend)((id)objc_getClass("NSAttributedString"), SEL_("alloc")), SEL_("initWithString:attributes:"), s, [self _openInsertAttributes]);
    ((void(*)(id, SEL, NSRange, id))objc_msgSend)(o->ts, SEL_("replaceCharactersInRange:withAttributedString:"), o->sel, as);
    o->sel = NSMakeRange(o->sel.location + [s length], 0); o->anchor = o->sel.location;
    [[NSNotificationCenter defaultCenter] postNotificationName:@"NSTextDidChangeNotification" object:self];
    id dg = [self respondsToSelector:@selector(delegate)] ? [self performSelector:@selector(delegate)] : nil; if ([dg respondsToSelector:@selector(textDidChange:)]) [dg performSelector:@selector(textDidChange:) withObject:[NSNotification notificationWithName:@"NSTextDidChangeNotification" object:self]];
    { id wc = [[self window] respondsToSelector:NSSelectorFromString(@"windowController")] ? [[self window] performSelector:NSSelectorFromString(@"windowController")] : nil; id doc = [wc respondsToSelector:@selector(document)] ? [wc performSelector:@selector(document)] : nil; if ([doc respondsToSelector:@selector(updateChangeCount:)]) ((void(*)(id, SEL, NSInteger))objc_msgSend)(doc, @selector(updateChangeCount:), 0); }		/* the document is edited (NSChangeDone) */
    [self display];
}
- (void)copy:(id)sender
{
    OpenTV *o = TV(self); if (!o->sel.length) return;
    NSString *t = [Str(o) substringWithRange:o->sel]; NSPasteboard *pb = [NSPasteboard generalPasteboard];
    [pb clearContents]; [pb setString:t forType:NSPasteboardTypeString];
}
- (void)cut:(id)sender { [self copy:sender]; if (TV(self)->sel.length) [self _openReplace:@""]; }
- (void)paste:(id)sender { NSString *t = [[NSPasteboard generalPasteboard] stringForType:NSPasteboardTypeString]; if ([t length]) [self _openReplace:t]; }
- (void)pasteAsPlainText:(id)sender { [self paste:sender]; }
- (void)selectAll:(id)sender { OpenTV *o = TV(self); o->sel = NSMakeRange(0, Len(o)); o->anchor = 0; [self display]; }
- (void)delete:(id)sender { if (TV(self)->sel.length) [self _openReplace:@""]; }
- (void)keyDown:(NSEvent *)e
{
    OpenTV *o = TV(self);
    if (getenv("OPEN_DEBUG")) fprintf(stderr, "open: textview keyDown %s ts=%p tlm=%p lm=%p len=%lu\n", [[e characters] UTF8String], (__bridge void *)o->ts, (__bridge void *)o->tlm, (__bridge void *)o->lm, (unsigned long)(o->ts ? Len(o) : 0)); NSString *c = [e characters]; unsigned short kc = [e keyCode]; NSUInteger len = Len(o);
    if (kc == 123 || kc == 124) {		/* left / right */
        /* by composed characters; with shift the end away from the anchor moves; without, a selection collapses to its side */
        BOOL extend = ([e modifierFlags] & NSEventModifierFlagShift) != 0;
        NSUInteger start = MIN(o->sel.location, len), end = MIN(NSMaxRange(o->sel), len);
        if (!o->sel.length || (o->anchor != start && o->anchor != end)) o->anchor = start;
        NSUInteger p = extend ? (o->anchor == start ? end : start) : (kc == 123 ? start : end);
        if (!o->sel.length || extend) {
            if (kc == 123 && p) p = [Str(o) rangeOfComposedCharacterSequenceAtIndex:p - 1].location;
            else if (kc == 124 && p < len) p = NSMaxRange([Str(o) rangeOfComposedCharacterSequenceAtIndex:p]);
        }
        if (extend) o->sel = NSMakeRange(MIN(o->anchor, p), MAX(o->anchor, p) - MIN(o->anchor, p));
        else { o->sel = NSMakeRange(p, 0); o->anchor = p; }
        [self display]; return;
    }
    if (kc == 125 || kc == 126) {		/* down / up: the point one line away */
        CGRect cr = [self _openCaretRect]; CGFloat lh = cr.size.height > 0 ? cr.size.height : 15;
        NSUInteger p = [self _openIndexAt:CGPointMake(cr.origin.x, cr.origin.y + (kc == 125 ? 1.5 * lh : -0.5 * lh))];
        o->sel = NSMakeRange(p, 0); o->anchor = p; [self display]; return;
    }
    if (kc == 51) {			/* delete */
        if (o->sel.length) [self _openReplace:@""]; else if (o->sel.location) { o->sel = NSMakeRange(o->sel.location - 1, 1); [self _openReplace:@""]; }
        return;
    }
    if ([c isEqualToString:@"\r"]) { [self _openReplace:@"\n"]; return; }
    if ([c length] && [c characterAtIndex:0] >= 32) [self _openReplace:c];
}
@end

/* ---- the Format menu: font, underline, alignment (test/font_probe.m) ---- */
@implementation NSTextView (OpenFormat)
- (void)_openEdited
{
    OpenTV *o = TV(self);
    [[NSNotificationCenter defaultCenter] postNotificationName:@"NSTextDidChangeNotification" object:self];
    id wc = [[self window] respondsToSelector:NSSelectorFromString(@"windowController")] ? [[self window] performSelector:NSSelectorFromString(@"windowController")] : nil;
    id doc = [wc respondsToSelector:@selector(document)] ? [wc performSelector:@selector(document)] : nil;
    if ([doc respondsToSelector:@selector(updateChangeCount:)]) ((void(*)(id, SEL, NSInteger))objc_msgSend)(doc, @selector(updateChangeCount:), 0);
    o->coloredLen = 0;
    [self display];
}
/* the selection; plain text has one font for everything */
- (NSRange)_openFormatRange { return [self isRichText] ? TV(self)->sel : NSMakeRange(0, Len(TV(self))); }
- (void)changeFont:(id)sender
{
    OpenTV *o = TV(self); NSRange r = [self _openFormatRange];
    if (!o->ts || ![sender respondsToSelector:@selector(convertFont:)]) return;
    if (!r.length) {
        NSMutableDictionary *t = [[self _openInsertAttributes] mutableCopy];
        NSFont *f = t[NSFontAttributeName] ?: [NSFont systemFontOfSize:13];
        t[NSFontAttributeName] = [sender performSelector:@selector(convertFont:) withObject:f]; o->typing = t; return;
    }
    for (NSUInteger i = r.location; i < NSMaxRange(r); ) {
        NSRange run;
        NSDictionary *a = ((id(*)(id, SEL, NSUInteger, NSRange *))objc_msgSend)(o->ts, SEL_("attributesAtIndex:effectiveRange:"), i, &run);
        NSUInteger end = MIN(NSMaxRange(run), NSMaxRange(r));
        NSFont *f = a[NSFontAttributeName] ?: [NSFont systemFontOfSize:13];
        ((void(*)(id, SEL, id, id, NSRange))objc_msgSend)(o->ts, SEL_("addAttribute:value:range:"), NSFontAttributeName, [sender performSelector:@selector(convertFont:) withObject:f], NSMakeRange(i, end - i));
        i = end;
    }
    [self _openEdited];
}
- (void)underline:(id)sender
{
    OpenTV *o = TV(self); NSRange r = [self _openFormatRange]; if (!r.length || !o->ts) return;
    id old = ((id(*)(id, SEL, id, NSUInteger, NSRange *))objc_msgSend)(o->ts, SEL_("attribute:atIndex:effectiveRange:"), NSUnderlineStyleAttributeName, r.location, NULL);
    if ([old integerValue]) ((void(*)(id, SEL, id, NSRange))objc_msgSend)(o->ts, SEL_("removeAttribute:range:"), NSUnderlineStyleAttributeName, r);
    else ((void(*)(id, SEL, id, id, NSRange))objc_msgSend)(o->ts, SEL_("addAttribute:value:range:"), NSUnderlineStyleAttributeName, @1, r);
    [self _openEdited];
}
/* alignment belongs to whole paragraphs */
- (void)_openAlign:(NSInteger)alignment
{
    OpenTV *o = TV(self); if (!o->ts || !Len(o)) return;
    NSRange r = [self isRichText] ? [Str(o) paragraphRangeForRange:o->sel] : NSMakeRange(0, Len(o));
    if (!r.length) return;
    id old = ((id(*)(id, SEL, id, NSUInteger, NSRange *))objc_msgSend)(o->ts, SEL_("attribute:atIndex:effectiveRange:"), @"NSParagraphStyle", r.location, NULL);
    id style = [(old ?: ((ID0)objc_msgSend)((id)objc_getClass("NSParagraphStyle"), SEL_("defaultParagraphStyle"))) mutableCopy];
    ((void(*)(id, SEL, NSInteger))objc_msgSend)(style, SEL_("setAlignment:"), alignment);
    ((void(*)(id, SEL, id, id, NSRange))objc_msgSend)(o->ts, SEL_("addAttribute:value:range:"), @"NSParagraphStyle", style, r);
    [self _openEdited];
}
- (void)alignLeft:(id)sender { [self _openAlign:0]; }
- (void)alignRight:(id)sender { [self _openAlign:1]; }
- (void)alignCenter:(id)sender { [self _openAlign:2]; }
- (void)alignJustified:(id)sender { [self _openAlign:3]; }
@end

/* the file wrapper of a path made from its contents: -[NSFileWrapper initWithURL:options:error:] asks Launch Services about the
 * item and fails when that service does not answer */
static id OpenWrapper(NSString *path)
{
    BOOL dir = NO; if (![[NSFileManager defaultManager] fileExistsAtPath:path isDirectory:&dir]) return nil;
    id fw = ((ID0)objc_msgSend)((id)objc_getClass("NSFileWrapper"), SEL_("alloc"));
    if (!dir) return ((ID1)objc_msgSend)(fw, SEL_("initRegularFileWithContents:"), [NSData dataWithContentsOfFile:path]);
    NSMutableDictionary *files = [NSMutableDictionary dictionary];
    for (NSString *n in [[NSFileManager defaultManager] contentsOfDirectoryAtPath:path error:NULL]) { id w = OpenWrapper([path stringByAppendingPathComponent:n]); if (w) files[n] = w; }
    return ((ID1)objc_msgSend)(fw, SEL_("initDirectoryWithFileWrappers:"), files);
}

/* ---- reading and writing RTF / RTFD (test/notes_probe.m).  The document types are the values of NSRTFTextDocumentType and NSRTFDTextDocumentType. ---- */
@implementation NSTextView (OpenRTF)
- (NSData *)_openData:(NSString *)type range:(NSRange)range
{
    return ((id(*)(id, SEL, NSRange, id, NSError **))objc_msgSend)(TV(self)->ts, SEL_("dataFromRange:documentAttributes:error:"), range, @{ @"DocumentType": type }, NULL);
}
- (NSData *)RTFFromRange:(NSRange)range { return [self _openData:@"NSRTF" range:range]; }
- (NSData *)RTFDFromRange:(NSRange)range { return [self _openData:@"NSRTFD" range:range]; }
- (BOOL)writeRTFDToFile:(NSString *)path atomically:(BOOL)atomically
{
    OpenTV *o = TV(self);
    NSFileWrapper *fw = ((id(*)(id, SEL, NSRange, id, NSError **))objc_msgSend)(o->ts, SEL_("fileWrapperFromRange:documentAttributes:error:"), NSMakeRange(0, Len(o)), @{ @"DocumentType": @"NSRTFD" }, NULL);
    /* always written atomically: AppKit replaces an existing package also when atomically is NO (test/notes_probe.m), and the
     * plain write of a file wrapper onto an existing directory fails with EEXIST */
    return [fw writeToURL:[NSURL fileURLWithPath:path] options:NSFileWrapperWritingAtomic originalContentsURL:nil error:NULL];
}
- (void)_openReplace:(NSRange)range with:(id)as
{
    OpenTV *o = TV(self);
    ((void(*)(id, SEL, NSRange, id))objc_msgSend)(o->ts, SEL_("replaceCharactersInRange:withAttributedString:"), range, as);
    o->sel = NSMakeRange(MIN(range.location + [(NSAttributedString *)as length], Len(o)), 0); o->anchor = o->sel.location; o->coloredLen = 0;
    [self display];
}
/* an RTFD package or an RTF file */
- (BOOL)readRTFDFromFile:(NSString *)path
{
    BOOL dir = NO; if (![[NSFileManager defaultManager] fileExistsAtPath:path isDirectory:&dir]) return NO;
    id as = ((ID0)objc_msgSend)((id)objc_getClass("NSAttributedString"), SEL_("alloc"));
    if (dir) as = ((id(*)(id, SEL, id, id *))objc_msgSend)(as, SEL_("initWithRTFDFileWrapper:documentAttributes:"), OpenWrapper(path), NULL);
    else as = ((id(*)(id, SEL, id, id, id *, NSError **))objc_msgSend)(as, SEL_("initWithData:options:documentAttributes:error:"), [NSData dataWithContentsOfFile:path], @{ @"DocumentType": @"NSRTF" }, NULL, NULL);
    if (!as) return NO;
    [self _openReplace:NSMakeRange(0, Len(TV(self))) with:as];
    return YES;
}
- (void)_openReplace:(NSRange)range data:(NSData *)data type:(NSString *)type
{
    id as = ((id(*)(id, SEL, id, id, id *, NSError **))objc_msgSend)(((ID0)objc_msgSend)((id)objc_getClass("NSAttributedString"), SEL_("alloc")), SEL_("initWithData:options:documentAttributes:error:"), data, @{ @"DocumentType": type }, NULL, NULL);
    if (as) [self _openReplace:range with:as];
}
- (void)replaceCharactersInRange:(NSRange)range withRTF:(NSData *)data { [self _openReplace:range data:data type:@"NSRTF"]; }
- (void)replaceCharactersInRange:(NSRange)range withRTFD:(NSData *)data { [self _openReplace:range data:data type:@"NSRTFD"]; }
@end

/* ---- the size limits of a text view: they start at the frame it is made with (test/layout_probe.m) ---- */
static const char kMinSize, kMaxSize;
@implementation NSTextView (OpenSizes)
- (CGSize)minSize { NSValue *v = objc_getAssociatedObject(self, &kMinSize); CGSize s = [self frame].size; if (v) [v getValue:&s]; return s; }
- (void)setMinSize:(CGSize)s { objc_setAssociatedObject(self, &kMinSize, [NSValue valueWithBytes:&s objCType:@encode(CGSize)], OBJC_ASSOCIATION_RETAIN); }
- (CGSize)maxSize { NSValue *v = objc_getAssociatedObject(self, &kMaxSize); CGSize s = [self frame].size; if (v) [v getValue:&s]; return s; }
- (void)setMaxSize:(CGSize)s { objc_setAssociatedObject(self, &kMaxSize, [NSValue valueWithBytes:&s objCType:@encode(CGSize)], OBJC_ASSOCIATION_RETAIN); }
@end
