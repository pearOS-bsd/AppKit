/* OpenPrint.m — printing to PDF: NSPrintOperation runs a view through the pages of its print info (knowsPageRange: /
 * rectForPage:, else automatic, clip or fit pagination), dataWithPDFInsideRect:, -[NSView print:] and -[NSDocument
 * printDocument:].  Page geometry follows test/print_probe.m on macOS.
 * Differences: there are no printers, so the print panel is a save panel for the PDF; no headers and footers, no accessory
 * views, no line-wise page breaks in a text view (adjustPageHeightNew:top:bottom:limit: is not asked). */
#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import "NSView.h"
#import "NSPrintInfo.h"
#import "NSPrintOperation.h"
#import "NSPrintPanel.h"

extern void OpenDrawViewTreePrint(NSView *v, CGContextRef cg, CGRect rect);
extern void OpenLayoutTree(NSView *view);
extern NSString *const NSPrintJobDisposition, *const NSPrintSaveJob, *const NSPrintCancelJob, *const NSPrintJobSavingURL,
    *const NSPrintHorizontalPagination, *const NSPrintVerticalPagination;
@interface NSObject (OpenPrintSavePanel)
+ (id)savePanel;
- (void)setNameFieldStringValue:(NSString *)name;
- (NSInteger)runModal;
- (NSURL *)URL;
- (NSString *)displayName;
- (NSPrintOperation *)printOperationWithSettings:(NSDictionary *)settings error:(NSError **)error;
@end
@interface NSView (OpenPrinting)
- (BOOL)knowsPageRange:(NSRange *)range;
- (CGRect)rectForPage:(NSInteger)page;
@end

enum { OpenPageAutomatic = 0, OpenPageFit = 1, OpenPageClip = 2 };

static void Page(CGContextRef cg, NSView *v, CGRect r, CGRect box, CGPoint at, CGFloat scale)
{
    CGContextBeginPage(cg, &box);
    CGContextSaveGState(cg);
    CGContextTranslateCTM(cg, at.x, at.y);
    CGContextScaleCTM(cg, scale, scale);
    CGContextClipToRect(cg, CGRectMake(0, 0, r.size.width, r.size.height));
    if ([v isFlipped]) { CGContextTranslateCTM(cg, 0, r.size.height); CGContextScaleCTM(cg, 1, -1); }
    CGContextTranslateCTM(cg, -r.origin.x, -r.origin.y);
    CGRect f = [v frame];
    CGContextTranslateCTM(cg, -f.origin.x, -f.origin.y);		/* the drawing of a view tree starts at the frame */
    OpenDrawViewTreePrint(v, cg, r);
    CGContextRestoreGState(cg);
    CGContextEndPage(cg);
}

/* the pages of the view on the paper of the print info, as a PDF */
static NSData *Paginate(NSView *v, NSPrintInfo *info)
{
    OpenLayoutTree(v);
    NSMutableData *data = [NSMutableData data];
    CGDataConsumerRef consumer = CGDataConsumerCreateWithCFData((__bridge CFMutableDataRef)data);
    CGSize paper = [info paperSize];
    CGRect box = CGRectMake(0, 0, paper.width, paper.height);
    CGContextRef cg = CGPDFContextCreate(consumer, &box, NULL);
    CGDataConsumerRelease(consumer);
    if (!cg) return nil;
    CGFloat left = [info leftMargin], top = paper.height - [info topMargin];
    CGFloat iw = paper.width - left - [info rightMargin], ih = paper.height - [info topMargin] - [info bottomMargin];
    CGFloat scale = [info scalingFactor] > 0 ? [info scalingFactor] : 1;
    NSInteger hp = [[info dictionary][NSPrintHorizontalPagination] integerValue], vp = [[info dictionary][NSPrintVerticalPagination] integerValue];
    if (![info dictionary][NSPrintHorizontalPagination]) hp = OpenPageClip;
    NSMutableArray *rects = [NSMutableArray array];
    NSRange range = NSMakeRange(1, 0);
    BOOL own = [v knowsPageRange:&range];
    if (getenv("OPEN_DEBUG")) fprintf(stderr, "open: print bounds %g %g own %d\n", [v bounds].size.width, [v bounds].size.height, own);
    CGRect b = [v bounds];		/* after it: a view may size itself for the paper when asked (TextEdit's print view) */
    if (own) {
        for (NSUInteger p = range.location; p < NSMaxRange(range); p++) { CGRect r = [v rectForPage:(NSInteger)p]; if (r.size.width <= 0 || r.size.height <= 0) break; [rects addObject:[NSValue valueWithBytes:&r objCType:@encode(CGRect)]]; }
    } else {
        if (hp == OpenPageFit && b.size.width * scale > iw) scale = iw / b.size.width;
        if (vp == OpenPageFit && b.size.height * scale > ih) scale = ih / b.size.height;
        CGFloat pw = iw / scale, ph = ih / scale;
        NSInteger cols = hp == OpenPageAutomatic ? MAX(1, (NSInteger)ceil(b.size.width / pw - 1e-6)) : 1;
        NSInteger rows = vp == OpenPageAutomatic ? MAX(1, (NSInteger)ceil(b.size.height / ph - 1e-6)) : 1;
        for (NSInteger row = 0; row < rows; row++)		/* from the top of the view */
            for (NSInteger col = 0; col < cols; col++) {
                CGFloat w = MIN(pw, b.size.width - col * pw), h = MIN(ph, b.size.height - row * ph);
                CGFloat y = [v isFlipped] ? b.origin.y + row * ph : CGRectGetMaxY(b) - row * ph - h;
                CGRect r = CGRectMake(b.origin.x + col * pw, y, w, h);
                [rects addObject:[NSValue valueWithBytes:&r objCType:@encode(CGRect)]];
            }
    }
    for (NSValue *value in rects) {
        CGRect r; [value getValue:&r];
        CGFloat w = r.size.width * scale, h = r.size.height * scale;
        CGFloat x = left + ([info isHorizontallyCentered] ? MAX(iw - w, 0) / 2 : 0);
        CGFloat t = top - ([info isVerticallyCentered] && (own || rects.count == 1) ? MAX(ih - h, 0) / 2 : 0);
        Page(cg, v, r, box, CGPointMake(x, t - h), scale);
    }
    CGPDFContextClose(cg);
    CGContextRelease(cg);
    return data;
}

static char kData, kRect, kPanel;

@implementation NSPrintOperation (OpenRun)
+ (NSPrintOperation *)PDFOperationWithView:(NSView *)view insideRect:(CGRect)rect toData:(NSMutableData *)data
{
    NSPrintOperation *op = [self printOperationWithView:view];
    [op setShowsPrintPanel:NO];
    objc_setAssociatedObject(op, &kData, data, OBJC_ASSOCIATION_RETAIN);
    objc_setAssociatedObject(op, &kRect, [NSValue valueWithBytes:&rect objCType:@encode(CGRect)], OBJC_ASSOCIATION_RETAIN);
    return op;
}
- (NSPrintPanel *)printPanel
{
    NSPrintPanel *p = objc_getAssociatedObject(self, &kPanel);
    if (!p) { p = [NSPrintPanel printPanel]; objc_setAssociatedObject(self, &kPanel, p, OBJC_ASSOCIATION_RETAIN); }
    return p;
}
- (void)setPrintPanel:(NSPrintPanel *)p { objc_setAssociatedObject(self, &kPanel, p, OBJC_ASSOCIATION_RETAIN); }
- (BOOL)runOperation
{
    NSView *v = [self view]; if (!v) return NO;
    NSMutableData *into = objc_getAssociatedObject(self, &kData);
    NSPrintInfo *info = [self printInfo];
    NSURL *url = [info dictionary][NSPrintJobSavingURL];
    if (getenv("OPEN_DEBUG")) fprintf(stderr, "open: print %s frame %g %g panel %d\n", class_getName([v class]), [v frame].size.width, [v frame].size.height, [self showsPrintPanel]);
    if (!into && [self showsPrintPanel]) {
        id panel = [NSClassFromString(@"NSSavePanel") savePanel];
        NSString *name = [self jobTitle] ?: @"Untitled";
        [panel setNameFieldStringValue:[[name stringByDeletingPathExtension] stringByAppendingPathExtension:@"pdf"]];
        NSInteger rc = [panel runModal]; if (getenv("OPEN_DEBUG")) fprintf(stderr, "open: print panel -> %ld\n", (long)rc);
        if (rc != 1) return NO;
        url = [panel URL];
    } else if (!into && ![[info dictionary][NSPrintJobDisposition] isEqual:NSPrintSaveJob]) {
        NSLog(@"NSPrintOperation: no printer; only printing to a PDF file works");
        return NO;
    }
    NSPrintOperation *old = [NSPrintOperation currentOperation];
    [NSPrintOperation setCurrentOperation:self];
    NSData *pdf = nil;
    if (into) {		/* the PDF of one rectangle: a page of its size */
        CGRect r; [(NSValue *)objc_getAssociatedObject(self, &kRect) getValue:&r];
        OpenLayoutTree(v);
        CGDataConsumerRef consumer = CGDataConsumerCreateWithCFData((__bridge CFMutableDataRef)into);
        CGRect box = CGRectMake(0, 0, r.size.width, r.size.height);
        CGContextRef cg = CGPDFContextCreate(consumer, &box, NULL);
        CGDataConsumerRelease(consumer);
        if (cg) { Page(cg, v, r, box, CGPointZero, 1); CGPDFContextClose(cg); CGContextRelease(cg); pdf = into; }
    } else pdf = Paginate(v, info);
    [NSPrintOperation setCurrentOperation:old];
    return pdf && (into || [pdf writeToURL:url atomically:YES]);
}
- (void)runOperationModalForWindow:(id)window delegate:(id)delegate didRunSelector:(SEL)selector contextInfo:(void *)context
{
    BOOL ok = [self runOperation];
    if (delegate && selector) ((void(*)(id, SEL, id, BOOL, void *))objc_msgSend)(delegate, selector, self, ok, context);
}
@end

@implementation NSView (OpenPrinting)
- (BOOL)knowsPageRange:(NSRange *)range { return NO; }
- (CGRect)rectForPage:(NSInteger)page { return CGRectZero; }
- (NSData *)dataWithPDFInsideRect:(CGRect)rect
{
    NSMutableData *data = [NSMutableData data];
    return [[NSPrintOperation PDFOperationWithView:self insideRect:rect toData:data] runOperation] ? data : nil;
}
- (void)print:(id)sender { [[NSPrintOperation printOperationWithView:self] runOperation]; }
@end

/* NSDocument: the menu item prints what the document's own print operation makes */
@interface OpenPrintDocument : NSObject @end
@implementation OpenPrintDocument
- (void)printDocumentWithSettings:(NSDictionary *)settings showPrintPanel:(BOOL)show delegate:(id)delegate didPrintSelector:(SEL)selector contextInfo:(void *)context
{
    NSError *error = nil;
    NSPrintOperation *op = [self printOperationWithSettings:settings ?: @{} error:&error];
    BOOL ok = NO;
    if (op) {
        [op setShowsPrintPanel:show];
        if (![op jobTitle]) [op setJobTitle:[self displayName]];
        ok = [op runOperation];
    }
    if (delegate && selector) ((void(*)(id, SEL, id, BOOL, void *))objc_msgSend)(delegate, selector, self, ok, context);
}
- (void)printDocument:(id)sender { [self printDocumentWithSettings:@{} showPrintPanel:YES delegate:nil didPrintSelector:NULL contextInfo:NULL]; }
+ (void)load
{
    Class document = NSClassFromString(@"NSDocument");
    for (NSString *name in @[ @"printDocumentWithSettings:showPrintPanel:delegate:didPrintSelector:contextInfo:", @"printDocument:" ]) {
        SEL s = NSSelectorFromString(name);
        Method m = class_getInstanceMethod(self, s);
        if (document) class_replaceMethod(document, s, method_getImplementation(m), method_getTypeEncoding(m));
    }
}
@end
