/* OpenNib.m — loading of compiled nibs (NIBArchive, the output of ibtool): -[NSBundle loadNibNamed:owner:topLevelObjects:].
 * An interpreter of the archive of its own (not NSKeyedUnarchiver): it builds our menus, windows and views from the objects and applies the connections.
 * Unknown classes are logged: `open: nib: unknown class X`. */
#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import "NSApplication.h"
#import "NSWindow.h"
#import "NSView.h"
#import "NSMenu.h"
#import "NSMenuItem.h"
#import "NSButton.h"
#import "NSTextField.h"
#import "NSScrollView.h"
#import "NSButtonCell.h"
#import "NSControl.h"
#import "NSCell.h"
#import "NSPopUpButton.h"
#import "NSMatrix.h"
#import "NSTabView.h"
#import "NSTabViewItem.h"
#import "NSBox.h"
#import "NSColor.h"
#import "NSFont.h"
#import "NSImage.h"
#import "NSUserDefaultsController.h"
#import "NSController.h"
#import "NSObjectController.h"
@interface NSObject (OpenNibTargets)
- (void)bind:(NSString *)b toObject:(id)o withKeyPath:(NSString *)kp options:(NSDictionary *)opts;
- (void)awakeFromNib;
- (void)_openShowSelected;
- (void)setToolTip:(NSString *)t;
@end

@interface NSView (OpenNibConstraints)
- (void)setTranslatesAutoresizingMaskIntoConstraints:(BOOL)flag;
- (void)addConstraint:(id)constraint;
- (void)_openSetContentPriority:(const double *)p compression:(int)compression;
@end
@interface NSObject (OpenNibConstraint)
+ (id)constraintWithItem:(id)a attribute:(NSInteger)x relatedBy:(NSInteger)r toItem:(id)b attribute:(NSInteger)y multiplier:(double)m constant:(double)c;
- (void)setPriority:(float)priority;
@end

@interface OpenRef : NSObject { @public NSUInteger i; } @end
@implementation OpenRef @end

@interface OpenNib : NSObject {
    NSData *d; NSMutableArray *objs;			/* each: @{@"c": class name, @"p": array of [key, value]} */
    NSMutableDictionary *cache; NSMutableArray *topLevel; id owner; NSUInteger pos;
}
- (instancetype)initWithData:(NSData *)data owner:(id)o;
- (BOOL)instantiate:(NSArray **)top;
@end

@implementation OpenNib
- (uint64_t)vint { const uint8_t *b = [d bytes]; uint64_t r = 0; int s = 0; for (;;) { uint8_t c = b[pos++]; r |= (uint64_t)(c & 0x7f) << s; s += 7; if (c & 0x80) return r; } }
- (instancetype)initWithData:(NSData *)data owner:(id)o
{
    self = [super init]; d = data; owner = o; cache = [NSMutableDictionary new]; topLevel = [NSMutableArray new];
    const uint8_t *b = [d bytes]; if ([d length] < 50 || memcmp(b, "NIBArchive", 10)) return nil;
    uint32_t h[10]; memcpy(h, b + 10, 40);
    uint32_t nobj = h[2], oobj = h[3], nkey = h[4], okey = h[5], nval = h[6], oval = h[7], ncls = h[8], ocls = h[9];
    NSMutableArray *keys = [NSMutableArray new], *cls = [NSMutableArray new], *vals = [NSMutableArray new]; NSMutableArray *oe = [NSMutableArray new];
    pos = okey; for (uint32_t i = 0; i < nkey; i++) { uint64_t n = [self vint]; [keys addObject:[[NSString alloc] initWithBytes:b + pos length:n encoding:NSUTF8StringEncoding] ?: @""]; pos += n; }
    pos = ocls; for (uint32_t i = 0; i < ncls; i++) { uint64_t n = [self vint], e = [self vint]; pos += 4 * e; NSString *s = [[NSString alloc] initWithBytes:b + pos length:(n && b[pos + n - 1] == 0 ? n - 1 : n) encoding:NSUTF8StringEncoding]; [cls addObject:s ?: @""]; pos += n; }
    pos = oval;
    for (uint32_t i = 0; i < nval; i++) {
        uint64_t k = [self vint]; uint8_t t = b[pos++]; id x = [NSNull null];
        switch (t) {
        case 0: x = @((int8_t)b[pos]); pos += 1; break;
        case 1: { int16_t v; memcpy(&v, b + pos, 2); x = @(v); pos += 2; break; }
        case 2: { int32_t v; memcpy(&v, b + pos, 4); x = @(v); pos += 4; break; }
        case 3: { int64_t v; memcpy(&v, b + pos, 8); x = @(v); pos += 8; break; }
        case 4: x = @YES; break; case 5: x = @NO; break;
        case 6: { float v; memcpy(&v, b + pos, 4); x = @(v); pos += 4; break; }
        case 7: { double v; memcpy(&v, b + pos, 8); x = @(v); pos += 8; break; }
        case 8: { uint64_t n = [self vint]; x = [NSData dataWithBytes:b + pos length:n]; pos += n; break; }
        case 9: break;
        case 10: { uint32_t v; memcpy(&v, b + pos, 4); OpenRef *r = [OpenRef new]; r->i = v; x = r; pos += 4; break; }
        default: return nil;
        }
        [vals addObject:@[keys[k], x]];
    }
    objs = [NSMutableArray new]; pos = oobj;
    for (uint32_t i = 0; i < nobj; i++) {
        uint64_t c = [self vint], vi = [self vint], vc = [self vint];
        [objs addObject:@{ @"c": cls[c], @"p": [vals subarrayWithRange:NSMakeRange(vi, vc)] }];
    }
    (void)oe; return self;
}
- (id)raw:(NSString *)key of:(NSUInteger)i { for (NSArray *kv in objs[i][@"p"]) if ([kv[0] isEqualToString:key]) return kv[1]; return nil; }
- (NSArray *)rawAll:(NSString *)key of:(NSUInteger)i { NSMutableArray *a = [NSMutableArray new]; for (NSArray *kv in objs[i][@"p"]) if ([kv[0] isEqualToString:key]) [a addObject:kv[1]]; return a; }
- (id)val:(id)x { return [x isKindOfClass:[OpenRef class]] ? [self decode:((OpenRef *)x)->i] : ([x isKindOfClass:[NSNull class]] ? nil : x); }
- (id)get:(NSString *)key of:(NSUInteger)i { return [self val:[self raw:key of:i]]; }
- (NSArray *)items:(NSUInteger)i { NSMutableArray *a = [NSMutableArray new]; for (NSArray *kv in objs[i][@"p"]) if ([kv[0] isEqualToString:@"UINibEncoderEmptyKey"] || [kv[0] isEqualToString:@"NS.objects"]) { id o = [self val:kv[1]]; if (o) [a addObject:o]; } return a; }
static CGRect ParseRect(NSString *s) { double a = 0, b = 0, c = 0, e = 0; sscanf([s UTF8String] ?: "", "{{%lf, %lf}, {%lf, %lf}}", &a, &b, &c, &e); return CGRectMake(a, b, c, e); }
static CGSize ParseSize(NSString *s) { double a = 0, b = 0; sscanf([s UTF8String] ?: "", "{%lf, %lf}", &a, &b); return CGSizeMake(a, b); }
- (NSString *)str:(id)o { return [o isKindOfClass:[NSString class]] ? o : nil; }

- (NSUInteger)ref:(NSString *)key of:(NSUInteger)i { id x = [self raw:key of:i]; return [x isKindOfClass:[OpenRef class]] ? ((OpenRef *)x)->i : NSNotFound; }
- (id)color:(NSUInteger)i
{
    NSString *cat = [self get:@"NSCatalogName" of:i], *name = [self get:@"NSColorName" of:i];
    if ([cat isEqualToString:@"System"] && name) { SEL sel = NSSelectorFromString(name); if ([NSColor respondsToSelector:sel]) return [NSColor performSelector:sel]; }
    NSData *d0 = [self raw:@"NSRGB" of:i] ?: [self raw:@"NSWhite" of:i];
    if ([d0 isKindOfClass:[NSData class]]) {
        NSString *t = [[NSString alloc] initWithData:d0 encoding:NSASCIIStringEncoding]; double c[4] = { 0, 0, 0, 1 };
        if ([self raw:@"NSRGB" of:i]) { sscanf([t UTF8String] ?: "", "%lf %lf %lf %lf", &c[0], &c[1], &c[2], &c[3]); return [NSColor colorWithCalibratedRed:c[0] green:c[1] blue:c[2] alpha:c[3]]; }
        c[1] = 1; sscanf([t UTF8String] ?: "", "%lf %lf", &c[0], &c[1]); return [NSColor colorWithCalibratedWhite:c[0] alpha:c[1]];
    }
    return [self get:@"NSColor" of:i];
}
/* NSCellFlags / NSCellFlags2 of an archived cell: state 0x80000000, disabled 0x20000000, editable 0x10000000, bordered 0x00800000, bezeled 0x00400000, selectable 0x00200000; alignment = bits 26..28 of the second word */
- (void)cell:(NSCell *)c from:(NSUInteger)ci
{
    uint32_t f = (uint32_t)[[self raw:@"NSCellFlags" of:ci] longLongValue], f2 = (uint32_t)[[self raw:@"NSCellFlags2" of:ci] longLongValue];
    [c setEnabled:!(f & 0x20000000)];
    [c setSelectable:(f & 0x00200000) != 0];
    [c setEditable:(f & 0x10000000) != 0];
    if (f & 0x00800000) [c setBordered:YES];
    if (f & 0x00400000) [c setBezeled:YES];
    [c setAlignment:(f2 >> 26) & 7];
    id font = [self get:@"NSSupport" of:ci]; if ([font isKindOfClass:[NSFont class]]) [c setFont:font];
    if ([self raw:@"NSTag" of:ci] && [c isKindOfClass:[NSActionCell class]]) [c setTag:[[self raw:@"NSTag" of:ci] integerValue]];
}
/* NSButtonFlags: the kind is told by the image of the button ("NSSwitch" = check box, "NSRadioButton" = radio) */
- (void)button:(NSButtonCell *)c cell:(NSUInteger)ci
{
    [self cell:c from:ci];
    cache[@(ci)] = c;		/* a connector may name the cell (a binding of its value) */
    id t = [self get:@"NSContents" of:ci]; if ([t isKindOfClass:[NSString class]]) [c setTitle:t];
    id k = [self get:@"NSKeyEquivalent" of:ci]; if ([k isKindOfClass:[NSString class]]) [c setKeyEquivalent:k];
    id ident = [self get:@"NSCellIdentifier" of:ci]; if (ident) [c setIdentifier:ident];
    id img = [self get:@"NSAlternateImage" of:ci] ?: [self get:@"NSNormalImage" of:ci];
    if ([img isEqual:@"NSSwitch"]) [c setButtonType:NSButtonTypeSwitch];
    else if ([img isEqual:@"NSRadioButton"]) [c setButtonType:NSButtonTypeRadio];
    if ([self raw:@"NSBezelStyle" of:ci]) [c setBezelStyle:[[self raw:@"NSBezelStyle" of:ci] integerValue]];
    [c setState:((uint32_t)[[self raw:@"NSCellFlags" of:ci] longLongValue] & 0x80000000) ? 1 : 0];
}
- (void)textField:(NSTextField *)v cell:(NSUInteger)ci
{
    [self cell:[v cell] from:ci];
    if ([v cell]) cache[@(ci)] = [v cell];
    id t = [self get:@"NSContents" of:ci]; if (t) [v setStringValue:[t isKindOfClass:[NSString class]] ? t : [t description]];
    id p = [self get:@"NSPlaceholderString" of:ci]; if ([p isKindOfClass:[NSString class]]) [v setPlaceholderString:p];
    id tc = [self get:@"NSTextColor" of:ci]; if (tc) [v setTextColor:tc];
    if ([[self raw:@"NSDrawsBackground" of:ci] boolValue]) [v setDrawsBackground:YES];
}
- (void)popUp:(NSPopUpButton *)v cell:(NSUInteger)ci
{
    [self cell:[v cell] from:ci];
    id m = [self get:@"NSMenu" of:ci]; if ([m isKindOfClass:[NSMenu class]]) [v setMenu:m];
    [v setPullsDown:[[self raw:@"NSPullDown" of:ci] boolValue]];
    id sel = [self get:@"NSMenuItem" of:ci];
    [v selectItemAtIndex:[[self raw:@"NSSelectedIndex" of:ci] integerValue]];
    if ([sel isKindOfClass:[NSMenuItem class]] && ![self raw:@"NSSelectedIndex" of:ci]) [v selectItem:sel];
}
- (void)matrix:(NSMatrix *)m of:(NSUInteger)i
{
    NSInteger rows = [[self raw:@"NSNumRows" of:i] integerValue], cols = [[self raw:@"NSNumCols" of:i] integerValue];
    NSString *cs = [self get:@"NSCellSize" of:i], *is = [self get:@"NSIntercellSpacing" of:i];
    if (cs) [m setCellSize:ParseSize(cs)];
    if (is) [m setIntercellSpacing:ParseSize(is)];
    [m renewRows:rows columns:cols];
    id refs = [self get:@"NSCells" of:i]; NSInteger j = 0;
    NSUInteger cellsObj = [self ref:@"NSCells" of:i];
    if (cellsObj == NSNotFound || ![refs isKindOfClass:[NSArray class]]) return;
    for (NSArray *kv in objs[cellsObj][@"p"]) {
        if (![kv[1] isKindOfClass:[OpenRef class]] || j >= rows * cols) continue;
        NSUInteger ci = ((OpenRef *)kv[1])->i;
        NSButtonCell *c = [[NSButtonCell alloc] init]; [self button:c cell:ci];
        [m putCell:c atRow:j / cols column:j % cols];
        if ([c state]) [m selectCellAtRow:j / cols column:j % cols];
        j++;
    }
}

- (id)decode:(NSUInteger)i
{
    NSNumber *key = @(i); id c = cache[key]; if (c) return [c isKindOfClass:[NSNull class]] ? nil : c;
    NSString *cn = objs[i][@"c"]; id r = nil;
    cache[key] = [NSNull null];			/* cycles: back references see nil */
    if ([cn isEqualToString:@"NSString"] || [cn isEqualToString:@"NSMutableString"] || [cn isEqualToString:@"NSLocalizableString"]) {
        NSData *bytes = [self raw:@"NS.bytes" of:i]; r = [bytes isKindOfClass:[NSData class]] ? [[NSString alloc] initWithData:bytes encoding:NSUTF8StringEncoding] : @"";
    } else if ([cn isEqualToString:@"NSArray"] || [cn isEqualToString:@"NSMutableArray"]) { r = [[self items:i] mutableCopy];
    } else if ([cn isEqualToString:@"NSSet"] || [cn isEqualToString:@"NSMutableSet"]) { r = [NSMutableSet setWithArray:[self items:i]];
    } else if ([cn isEqualToString:@"NSDictionary"] || [cn isEqualToString:@"NSMutableDictionary"]) {
        NSArray *k = [self get:@"NS.keys" of:i], *v = [self get:@"NS.objects" of:i]; NSMutableDictionary *m = [NSMutableDictionary new];
        if (k) for (NSUInteger j = 0; j < MIN([k count], [v count]); j++) m[k[j]] = v[j];
        else { NSArray *a = [self items:i]; for (NSUInteger j = 0; j + 1 < [a count]; j += 2) m[a[j]] = a[j + 1]; }		/* keys and values alternate */
        r = m;
    } else if ([cn isEqualToString:@"NSNumber"]) {
        id n = [self raw:@"NS.intval" of:i] ?: [self raw:@"NS.dblval" of:i] ?: [self raw:@"NS.boolval" of:i]; r = n ?: @0;
    } else if ([cn isEqualToString:@"NSColor"]) { r = [self color:i];
    } else if ([cn isEqualToString:@"NSFont"]) {
        NSString *name = [self get:@"NSName" of:i]; CGFloat size = [[self raw:@"NSSize" of:i] doubleValue];
        if (!name || [name hasPrefix:@"."]) r = [name rangeOfString:@"Bold"].length || [name rangeOfString:@"Emphasized"].length ? [NSFont boldSystemFontOfSize:size] : [NSFont systemFontOfSize:size];
        else r = [NSFont fontWithName:name size:size] ?: [NSFont systemFontOfSize:size];
    } else if ([cn isEqualToString:@"NSCustomResource"]) { r = [self get:@"NSResourceName" of:i];
    } else if ([cn isEqualToString:@"NSButtonImageSource"]) { r = [self get:@"NSImageName" of:i];
    } else if ([cn isEqualToString:@"NSTabViewItem"]) {
        NSTabViewItem *it = [[NSTabViewItem alloc] initWithIdentifier:[self get:@"NSIdentifier" of:i]]; cache[key] = it; r = it;
        [it setLabel:[self get:@"NSLabel" of:i] ?: @""]; id v = [self get:@"NSView" of:i]; if ([v isKindOfClass:[NSView class]]) [it setView:v];
    } else if ([cn isEqualToString:@"NSUserDefaultsController"]) {
        NSUserDefaultsController *u = [[self raw:@"NSSharedInstance" of:i] boolValue] ? [NSUserDefaultsController sharedUserDefaultsController] : [[NSUserDefaultsController alloc] initWithDefaults:nil initialValues:nil];
        if ([self raw:@"NSAppliesImmediately" of:i]) [u setAppliesImmediately:[[self raw:@"NSAppliesImmediately" of:i] boolValue]];
        r = u;
    } else if ([cn isEqualToString:@"NSObjectController"]) {
        NSObjectController *oc = [[NSObjectController alloc] initWithContent:nil]; r = oc;
        Class k = NSClassFromString([self get:@"NSObjectClassName" of:i] ?: @""); if (k) [oc setObjectClass:k];
        if ([self raw:@"NSEditable" of:i]) [oc setEditable:[[self raw:@"NSEditable" of:i] boolValue]];
    } else if ([cn isEqualToString:@"NSValue"]) { id s = [self get:@"NS.sizeval" of:i] ?: [self get:@"NS.rectval" of:i] ?: [self get:@"NS.pointval" of:i]; r = s ?: @"";
    } else if ([cn isEqualToString:@"NSCustomObject"]) {
        NSString *name = [self get:@"NSClassName" of:i];
        if ([name isEqualToString:@"NSApplication"] && owner) r = owner;
        else if ([name isEqualToString:@"NSApplication"]) r = [NSApplication sharedApplication];
        else {
            Class k = NSClassFromString(name);
            if (!k) { NSString *mod = nil; id ref = [self get:@"IBClassReference" of:i]; (void)ref; mod = [[NSBundle mainBundle] objectForInfoDictionaryKey:@"CFBundleExecutable"]; k = NSClassFromString([NSString stringWithFormat:@"%@.%@", mod, name]); }
            r = k ? [[k alloc] init] : nil; if (!k) fprintf(stderr, "open: nib: custom object class %s not found\n", [name UTF8String]);
        }
    } else if ([cn isEqualToString:@"NSMenu"]) {
        NSMenu *m = [[NSMenu alloc] initWithTitle:[self get:@"NSTitle" of:i] ?: @""]; cache[key] = m; r = m;
        for (NSMenuItem *it in [self get:@"NSMenuItems" of:i] ?: @[]) if ([it isKindOfClass:[NSMenuItem class]]) [m addItem:it];
        NSString *nm = [self get:@"NSName" of:i];		/* the menus the application knows by name */
        if ([nm isEqualToString:@"_NSMainMenu"]) [NSApp setMainMenu:m];
        else if ([nm isEqualToString:@"_NSWindowsMenu"] && [NSApp respondsToSelector:@selector(setWindowsMenu:)]) [NSApp performSelector:@selector(setWindowsMenu:) withObject:m];
        else if ([nm isEqualToString:@"_NSServicesMenu"] && [NSApp respondsToSelector:@selector(setServicesMenu:)]) [NSApp performSelector:@selector(setServicesMenu:) withObject:m];
        else if ([nm isEqualToString:@"_NSHelpMenu"] && [NSApp respondsToSelector:@selector(setHelpMenu:)]) [NSApp performSelector:@selector(setHelpMenu:) withObject:m];
    } else if ([cn isEqualToString:@"NSMenuItem"]) {
        NSMenuItem *it;
        if ([[self raw:@"NSIsSeparator" of:i] boolValue]) it = [NSMenuItem separatorItem];
        else it = [[NSMenuItem alloc] initWithTitle:[self get:@"NSTitle" of:i] ?: @"" action:NULL keyEquivalent:[self get:@"NSKeyEquiv" of:i] ?: @""];
        cache[key] = it; r = it;
        [it setTag:[[self raw:@"NSTag" of:i] integerValue]];
        if ([self raw:@"NSState" of:i]) [it setState:[[self raw:@"NSState" of:i] integerValue]];
        if ([[self raw:@"NSIsDisabled" of:i] boolValue]) [it setEnabled:NO];
        if ([self raw:@"NSKeyEquivModMask" of:i] && ![it isSeparatorItem]) [it setKeyEquivalentModifierMask:[[self raw:@"NSKeyEquivModMask" of:i] unsignedIntegerValue]];
        id sub = [self get:@"NSSubmenu" of:i]; if ([sub isKindOfClass:[NSMenu class]]) [it setSubmenu:sub];
    } else if ([cn isEqualToString:@"NSWindowTemplate"]) {
        CGRect f = ParseRect([self get:@"NSWindowRect" of:i]); NSUInteger mask = [[self raw:@"NSWindowStyleMask" of:i] unsignedIntegerValue];
        Class k = NSClassFromString([self get:@"NSWindowClass" of:i] ?: @"NSWindow") ?: [NSWindow class];
        NSWindow *w = [[k alloc] initWithContentRect:f styleMask:mask backing:NSBackingStoreBuffered defer:NO]; cache[key] = w; r = w;
        id title = [self get:@"NSWindowTitle" of:i]; if (title) [w setTitle:title];
        id cv = [self get:@"NSWindowView" of:i]; if ([cv isKindOfClass:[NSView class]]) { [cv setFrame:CGRectMake(0, 0, f.size.width, f.size.height)]; [w setContentView:cv]; }
    } else if ([cn isEqualToString:@"NSView"] || [cn isEqualToString:@"NSCustomView"] || [cn isEqualToString:@"NSBox"] || [cn isEqualToString:@"NSScrollView"] || [cn isEqualToString:@"NSClipView"] || [cn isEqualToString:@"NSTextView"]
               || [cn isEqualToString:@"NSTextField"] || [cn isEqualToString:@"NSButton"] || [cn isEqualToString:@"NSPopUpButton"] || [cn isEqualToString:@"NSSlider"] || [cn isEqualToString:@"NSProgressIndicator"] || [cn isEqualToString:@"NSTableView"]
               || [cn isEqualToString:@"NSClassSwapper"] || [cn isEqualToString:@"NSScroller"] || [cn isEqualToString:@"NSSplitView"] || [cn isEqualToString:@"NSTabView"] || [cn isEqualToString:@"NSImageView"] || [cn isEqualToString:@"NSSecureTextField"] || [cn isEqualToString:@"NSSearchField"] || [cn isEqualToString:@"NSStackView"] || [cn isEqualToString:@"NSMatrix"]) {
        NSString *cc = ([cn isEqualToString:@"NSCustomView"] || [cn isEqualToString:@"NSClassSwapper"]) ? [self get:@"NSClassName" of:i] : cn; Class k = NSClassFromString(cc) ?: NSClassFromString([self get:@"NSOriginalClassName" of:i] ?: cn);
        if (![k isSubclassOfClass:[NSView class]]) { r = k ? [[k alloc] init] : nil; cache[key] = r ?: [NSNull null]; return r; }			/* a class swapper can stand for a cell or another object that is no view */
        id frameStr = [self get:@"NSFrame" of:i]; CGRect f = frameStr ? ParseRect(frameStr) : CGRectMake(0, 0, ParseSize([self get:@"NSFrameSize" of:i]).width, ParseSize([self get:@"NSFrameSize" of:i]).height);
        NSView *v = [[k alloc] initWithFrame:f]; cache[key] = v; r = v;
        { NSUInteger vf = [[self raw:@"NSvFlags" of:i] respondsToSelector:@selector(unsignedIntegerValue)] ? [[self raw:@"NSvFlags" of:i] unsignedIntegerValue] : 0; if (vf & 0x3f) [v setAutoresizingMask:vf & 0x3f]; }
        for (id sv in [self get:@"NSSubviews" of:i] ?: @[]) {
            if (![sv isKindOfClass:[NSView class]]) continue;
            if ([v isKindOfClass:[NSScrollView class]] && [sv isKindOfClass:NSClassFromString(@"NSClipView")]) { NSView *dv = [[sv subviews] firstObject]; if (dv) { [dv removeFromSuperview]; [(NSScrollView *)v setDocumentView:dv]; } continue; }		/* the scroll view has its own clip view */
            [v addSubview:sv];
        }
        if ([self raw:@"NSTag" of:i] && [v respondsToSelector:@selector(setTag:)]) [(NSControl *)v setTag:[[self raw:@"NSTag" of:i] integerValue]];
        if ([[self raw:@"NSHidden" of:i] boolValue]) [v setHidden:YES];
        if ([self raw:@"NSDoNotTranslateAutoresizingMask" of:i]) [v setTranslatesAutoresizingMaskIntoConstraints:NO];		/* the key alone says it: AppKit writes it with either value (test/nib_probe.m) */
        { NSUInteger g = [self ref:@"IBNSSafeAreaLayoutGuide" of:i]; if (g != NSNotFound) cache[[NSString stringWithFormat:@"guide%lu", (unsigned long)g]] = v; }
        for (int o = 0; o < 2; o++) {		/* "{horizontal, vertical}" */
            id s = [self get:o ? @"NSAntiCompressionPriority" : @"NSHuggingPriority" of:i]; double p[2];
            if ([s isKindOfClass:[NSString class]] && sscanf([s UTF8String], "{%lf, %lf}", p, p + 1) == 2) [v _openSetContentPriority:p compression:o];
        }
        if ([self raw:@"NSEnabled" of:i] && [v respondsToSelector:@selector(setEnabled:)]) [(NSControl *)v setEnabled:[[self raw:@"NSEnabled" of:i] boolValue]];
        NSUInteger ci = [self ref:@"NSCell" of:i];
        NSString *ident = [self get:@"NSReuseIdentifierKey" of:i];
        if (ident && [v respondsToSelector:@selector(setIdentifier:)]) [v setIdentifier:ident];
        if ([v isKindOfClass:[NSControl class]] && ci != NSNotFound && [objs[ci][@"c"] isEqualToString:@"NSClassSwapper"]) {		/* a cell class of the application */
            Class cc = NSClassFromString([self get:@"NSClassName" of:ci] ?: @"");
            if ([cc isSubclassOfClass:[NSCell class]]) { NSCell *own = [[cc alloc] init]; if (own) [(NSControl *)v setCell:own]; }
        }
        if ([v isKindOfClass:[NSPopUpButton class]] && ci != NSNotFound) [self popUp:(NSPopUpButton *)v cell:ci];
        else if ([v isKindOfClass:[NSButton class]] && ci != NSNotFound) [self button:[(NSButton *)v cell] cell:ci];
        else if ([v isKindOfClass:[NSTextField class]] && ci != NSNotFound) [self textField:(NSTextField *)v cell:ci];
        else if ([v isKindOfClass:[NSMatrix class]]) [self matrix:(NSMatrix *)v of:i];
        else if ([v isKindOfClass:[NSTabView class]]) {
            id sel = [self get:@"NSSelectedTabViewItem" of:i];
            for (id sv in [v subviews]) [sv removeFromSuperview];		/* the view of the selected item is also a subview in the archive */
            for (NSTabViewItem *it in [self get:@"NSTabViewItems" of:i] ?: @[]) if ([it isKindOfClass:[NSTabViewItem class]]) [(NSTabView *)v addTabViewItem:it];
            if (sel) [(NSTabView *)v selectTabViewItemAtIndex:[(NSTabView *)v indexOfTabViewItem:sel]];
            [(NSTabView *)v _openShowSelected];
        } else if ([v isKindOfClass:[NSBox class]]) {
            id content = [self get:@"NSContentView" of:i]; if ([content isKindOfClass:[NSView class]] && [content superview] != v) [v addSubview:content];
            if ([self raw:@"NSBoxType" of:i]) [(NSBox *)v setBoxType:[[self raw:@"NSBoxType" of:i] integerValue]];
            if ([self raw:@"NSTitlePosition" of:i]) [(NSBox *)v setTitlePosition:[[self raw:@"NSTitlePosition" of:i] integerValue]];
        }
        { id doc = [self get:@"NSDocView" of:i]; if ([doc isKindOfClass:[NSView class]]) [v addSubview:doc]; }			/* the clip view holds the document view */
    } else if ([cn hasPrefix:@"NSNib"] && [cn hasSuffix:@"Connector"]) {
        r = nil;			/* applied after everything is built */
    } else if ([cn isEqualToString:@"NSLayoutConstraint"]) {
        r = @{ @"openConstraint": @(i) };		/* made after the views (-constraints:) */
    } else if ([cn hasPrefix:@"NSIB"] || [cn isEqualToString:@"IBClassReference"] || [cn hasSuffix:@"Formatter"] || [cn hasSuffix:@"Cell"]) {
        r = nil;			/* applied after everything is built */
    } else { fprintf(stderr, "open: nib: unknown class %s\n", [cn UTF8String]); }
    cache[key] = r ?: [NSNull null]; return r;
}

/* the constraints of the views: CoreAutoLayout's objects from the archived attributes.  NSSpace, the standard spacing:
 * 20 pt from a view to the edge of its container, 8 pt between two views. */
- (id)constraintItem:(NSString *)key of:(NSUInteger)i
{
    id x = [self get:key of:i];
    if ([x isKindOfClass:[NSView class]]) return x;
    NSUInteger r = [self ref:key of:i];		/* a safe area guide stands for its view */
    return r == NSNotFound ? nil : cache[[NSString stringWithFormat:@"guide%lu", (unsigned long)r]];
}
/* between two views: 8 pt; above one another, two check boxes 6 pt and two regular text fields 10 pt (measured with "V:[a]-[b]") */
- (double)standardSpacing:(NSView *)a and:(NSView *)b vertical:(BOOL)vertical
{
    if (!vertical) return 8;
    BOOL (^check)(NSView *) = ^BOOL(NSView *v) { if (![v isKindOfClass:[NSButton class]] || [v isKindOfClass:[NSPopUpButton class]]) return NO; NSInteger t = [(NSButtonCell *)[(NSButton *)v cell] _openButtonType]; return t == NSButtonTypeSwitch || t == NSButtonTypeRadio; };
    BOOL (^field)(NSView *) = ^BOOL(NSView *v) { return [v isKindOfClass:[NSTextField class]] && [(NSTextField *)v isEditable] && [[(NSTextField *)v font] pointSize] >= 12; };
    return check(a) && check(b) ? 6 : field(a) && field(b) ? 10 : 8;
}
- (void)constraints:(NSUInteger)j
{
    id view = [self decode:j];
    if (![view isKindOfClass:[NSView class]]) return;
    for (id marker in [self get:@"NSViewConstraints" of:j] ?: @[]) {
        if (![marker isKindOfClass:[NSDictionary class]] || !marker[@"openConstraint"]) continue;
        NSUInteger i = [marker[@"openConstraint"] unsignedIntegerValue];
        NSView *a = [self constraintItem:@"NSFirstItem" of:i], *b = [self constraintItem:@"NSSecondItem" of:i];
        if (!a || ([self raw:@"NSSecondItem" of:i] && !b)) { fprintf(stderr, "open: nib: a constraint of an item we do not make\n"); continue; }
        NSInteger x = [[self raw:@"NSFirstAttributeV2" of:i] ?: [self raw:@"NSFirstAttribute" of:i] integerValue];
        NSInteger y = [[self raw:@"NSSecondAttributeV2" of:i] ?: [self raw:@"NSSecondAttribute" of:i] integerValue];
        double m = [self raw:@"NSMultiplier" of:i] ? [[self get:@"NSMultiplier" of:i] doubleValue] : 1;
        double k = [[self get:@"NSConstantV2" of:i] ?: [self get:@"NSConstant" of:i] doubleValue];
        if ([[self get:@"NSSymbolicConstant" of:i] isEqual:@"NSSpace"]) k = b && ([a isDescendantOf:b] || [b isDescendantOf:a]) ? 20 : [self standardSpacing:a and:b vertical:x == 3 || x == 4 || (x >= 10 && x <= 12)];
        @try {
            id c = [objc_getClass("NSLayoutConstraint") constraintWithItem:a attribute:x relatedBy:[[self raw:@"NSRelation" of:i] integerValue] toItem:b attribute:b ? y : 0 multiplier:m constant:k];
            if ([self raw:@"NSPriority" of:i]) [c setPriority:[[self get:@"NSPriority" of:i] floatValue]];
            [view addConstraint:c];
        } @catch (NSException *e) { fprintf(stderr, "open: nib: constraint: %s\n", [[e reason] UTF8String]); }
    }
}
- (BOOL)instantiate:(NSArray **)top
{
    NSUInteger root = 1;				/* the NSIBObjectData object */
    if (![objs[root][@"c"] isEqualToString:@"NSIBObjectData"]) { for (NSUInteger j = 0; j < [objs count]; j++) if ([objs[j][@"c"] isEqualToString:@"NSIBObjectData"]) root = j; }
    { id rr = [self raw:@"NSRoot" of:root]; if ([rr isKindOfClass:[OpenRef class]] && owner) cache[@(((OpenRef *)rr)->i)] = owner; }		/* File's Owner is the object the caller passed */
    for (id o in [self get:@"NSObjectsKeys" of:root] ?: @[]) (void)o;		/* decoding walks the graph through the connections and the windows */
    NSArray *conns = [self get:@"NSConnections" of:root] ?: @[];
    NSUInteger n = [objs count];
    for (NSUInteger j = 0; j < n; j++) { NSString *c = objs[j][@"c"]; if ([c isEqualToString:@"NSWindowTemplate"] || [c isEqualToString:@"NSMenu"]) [self decode:j]; }
    for (NSUInteger j = 0; j < n; j++) {
        NSString *c = objs[j][@"c"]; BOOL outlet = [c isEqualToString:@"NSNibOutletConnector"], control = [c isEqualToString:@"NSNibControlConnector"]; if (!outlet && !control) continue;
        id src = [self get:@"NSSource" of:j], dst = [self get:@"NSDestination" of:j]; NSString *label = [self get:@"NSLabel" of:j]; if (!src || !label) continue;
        @try {
            if (getenv("OPEN_DEBUG")) fprintf(stderr, "open: nib: %s %s.%s = %s\n", outlet ? "outlet" : "action", src ? class_getName([src class]) : "nil", [label UTF8String], dst ? class_getName([dst class]) : "nil");
            if (outlet) [src setValue:dst forKey:label];
            else { SEL a = NSSelectorFromString(label); if ([src respondsToSelector:@selector(setTarget:)]) [src performSelector:@selector(setTarget:) withObject:dst]; if ([src respondsToSelector:@selector(setAction:)]) ((void(*)(id, SEL, SEL))objc_msgSend)(src, @selector(setAction:), a); }
        } @catch (NSException *e) { fprintf(stderr, "open: nib: connection %s failed: %s\n", [label UTF8String], [[e reason] UTF8String]); }
    }
    (void)conns;
    for (NSUInteger j = 0; j < n; j++) {		/* the bindings (NSNibBindingConnector): bind after the outlets, as the controllers' content is an outlet of the owner */
        if (![objs[j][@"c"] isEqualToString:@"NSNibBindingConnector"]) continue;
        id src = [self get:@"NSSource" of:j], dst = [self get:@"NSDestination" of:j];
        NSString *binding = [self get:@"NSBinding" of:j], *kp = [self get:@"NSKeyPath" of:j];
        if (!src || !dst || !binding || !kp) continue;
        @try { [src bind:binding toObject:dst withKeyPath:kp options:[self get:@"NSOptions" of:j]]; }
        @catch (NSException *e) { fprintf(stderr, "open: nib: binding %s failed: %s\n", [binding UTF8String], [[e reason] UTF8String]); }
    }
    for (NSUInteger j = 0; j < n; j++) {
        if (![objs[j][@"c"] isEqualToString:@"NSIBUserDefinedRuntimeAttributesConnector"]) continue;
        id o = [self get:@"NSObject" of:j]; NSArray *k = [self get:@"NSKeyPaths" of:j], *v = [self get:@"NSValues" of:j];
        for (NSUInteger x = 0; x < MIN([k count], [v count]); x++) @try { [o setValue:v[x] forKeyPath:k[x]]; } @catch (NSException *e) { }
    }
    for (NSUInteger j = 0; j < n; j++) if ([self raw:@"NSViewConstraints" of:j]) [self constraints:j];
    for (id o in [cache allValues]) if ([o isKindOfClass:[NSTabView class]]) [(NSTabView *)o _openShowSelected];		/* the tab view may have been sized after its item view */
    /* -awakeFromNib: every object the nib made, then File's Owner */
    for (id o in [cache allValues]) if (o != owner && ![o isKindOfClass:[NSNull class]] && [o respondsToSelector:@selector(awakeFromNib)]) [o awakeFromNib];
    if ([owner respondsToSelector:@selector(awakeFromNib)]) [owner awakeFromNib];
    for (id vw in [self get:@"NSVisibleWindows" of:root] ?: @[]) if ([vw isKindOfClass:[NSWindow class]]) [vw makeKeyAndOrderFront:nil];
    /* the top level objects: those whose parent (NSObjectsValues, side by side with NSObjectsKeys) is the root, File's Owner */
    NSMutableArray *t = [NSMutableArray new];
    NSArray *keys = [self get:@"NSObjectsKeys" of:root], *parents = [self get:@"NSObjectsValues" of:root];
    id fileOwner = [self get:@"NSRoot" of:root];
    for (NSUInteger x = 0; x < MIN([keys count], [parents count]); x++) {
        id o = keys[x];
        if (parents[x] != fileOwner || o == fileOwner) continue;
        if ([o isKindOfClass:[NSView class]] || [o isKindOfClass:[NSWindow class]] || [o isKindOfClass:[NSMenu class]] || [o isKindOfClass:[NSController class]]) [t addObject:o];
    }
    if (top) *top = t;
    for (id v in [cache allValues]) if ([v isKindOfClass:[NSMenu class]] && [NSApp mainMenu] == nil) { /* the first menu without a super menu is the main menu */ }
    return YES;
}
@end

@implementation NSBundle (OpenNib)
- (BOOL)loadNibNamed:(NSString *)name owner:(id)owner topLevelObjects:(NSArray **)top
{
    NSString *p = [self pathForResource:name ofType:@"nib"];
    if (!p) { fprintf(stderr, "open: nib %s not found\n", [name UTF8String]); return NO; }
    NSData *data = [NSData dataWithContentsOfFile:p]; if (!data) { data = [NSData dataWithContentsOfFile:[p stringByAppendingPathComponent:@"keyedobjects.nib"]]; }
    OpenNib *n = [[OpenNib alloc] initWithData:data owner:owner];
    if (!n) { fprintf(stderr, "open: nib %s: not a NIBArchive\n", [p UTF8String]); return NO; }
    NSArray *t = nil; BOOL ok = [n instantiate:&t]; if (top) *top = t;
    if (owner) objc_setAssociatedObject(owner, (__bridge const void *)name, n, OBJC_ASSOCIATION_RETAIN);			/* the objects of the nib live as long as its owner (outlets are often weak) */
    else { static NSMutableArray *keep; if (!keep) keep = [NSMutableArray new]; [keep addObject:n]; }
    fprintf(stderr, "open: nib %s loaded (%lu top-level objects)\n", [name UTF8String], (unsigned long)[t count]);
    return ok;
}
@end
