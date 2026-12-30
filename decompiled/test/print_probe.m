// Printing to a PDF file (no panel) and the PDF of a view. Run on macOS against Apple's AppKit and against ours: the output
// must agree.  Each page is rendered and the box of what is painted on it is printed (PDF coordinates, whole points).
#import <Cocoa/Cocoa.h>

@interface Blocks : NSView { @public int drawn; BOOL flip, ownPages; } @end
@implementation Blocks
- (BOOL)isFlipped { return flip; }
- (void)drawRect:(NSRect)r
{
    [[NSColor blackColor] set];
    NSRect b = self.bounds;
    NSRectFill(NSMakeRect(0, 0, 40, 20));					/* one corner */
    NSRectFill(NSMakeRect(b.size.width - 10, b.size.height - 30, 10, 30));	/* the opposite one */
}
- (BOOL)knowsPageRange:(NSRangePointer)range { if (!ownPages) return NO; *range = NSMakeRange(1, 3); return YES; }
- (NSRect)rectForPage:(NSInteger)page { return NSMakeRect(0, (page - 1) * 100, 200, 100); }
@end

static void Pages(const char *tag, CFDataRef data)
{
    CGDataProviderRef p = CGDataProviderCreateWithCFData(data);
    CGPDFDocumentRef d = p ? CGPDFDocumentCreateWithProvider(p) : NULL;
    size_t n = d ? CGPDFDocumentGetNumberOfPages(d) : 0;
    printf("%s pages %zu\n", tag, n);
    for (size_t i = 1; i <= n && i <= 6; i++) {
        CGPDFPageRef page = CGPDFDocumentGetPage(d, i);
        CGRect m = CGPDFPageGetBoxRect(page, kCGPDFMediaBox);
        int w = (int)m.size.width, h = (int)m.size.height;
        unsigned char *px = calloc(w * h, 4);
        CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
        CGContextRef cg = CGBitmapContextCreate(px, w, h, 8, w * 4, cs, (CGBitmapInfo)kCGImageAlphaPremultipliedLast);
        CGContextDrawPDFPage(cg, page);
        int x0 = w, y0 = h, x1 = -1, y1 = -1;
        for (int y = 0; y < h; y++) for (int x = 0; x < w; x++) if (px[(y * w + x) * 4 + 3] > 128) { x0 = MIN(x0, x); x1 = MAX(x1, x); y0 = MIN(y0, y); y1 = MAX(y1, y); }
        printf("%s page %zu media %d %d ink %d %d %d %d\n", tag, i, w, h, x1 < 0 ? 0 : x0, x1 < 0 ? 0 : h - 1 - y1, x1 - x0 + 1, y1 - y0 + 1);
        CGContextRelease(cg); CGColorSpaceRelease(cs); free(px);
    }
}

static void Print(const char *tag, Blocks *v, NSDictionary *more)
{
    NSURL *u = [NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:@"print_probe.pdf"]];
    [[NSFileManager defaultManager] removeItemAtURL:u error:NULL];
    NSPrintInfo *i = [[NSPrintInfo alloc] initWithDictionary:@{}];
    i.paperSize = NSMakeSize(612, 792);
    i.leftMargin = i.rightMargin = 72; i.topMargin = i.bottomMargin = 90;
    i.jobDisposition = NSPrintSaveJob;
    i.dictionary[NSPrintJobSavingURL] = u;
    [i.dictionary addEntriesFromDictionary:more];
    NSPrintOperation *op = [NSPrintOperation printOperationWithView:v printInfo:i];
    op.showsPrintPanel = NO; op.showsProgressPanel = NO;
    BOOL ok = [op runOperation];
    printf("%s ok %d\n", tag, ok);
    NSData *d = [NSData dataWithContentsOfURL:u];
    if (d) Pages(tag, (__bridge CFDataRef)d);
    [[NSFileManager defaultManager] removeItemAtURL:u error:NULL];
}

static Blocks *Make(CGFloat w, CGFloat h, BOOL flip)
{
    Blocks *v = [[Blocks alloc] initWithFrame:NSMakeRect(0, 0, w, h)];
    v->flip = flip;
    return v;
}

int main(void)
{
    @autoreleasepool {
        [NSApplication sharedApplication];
        setvbuf(stdout, NULL, _IONBF, 0);
        NSPrintInfo *s = [NSPrintInfo sharedPrintInfo];
        printf("defaults margins %g %g %g %g centered %d %d pagination %ld %ld scale %g\n", s.leftMargin, s.rightMargin, s.topMargin,
               s.bottomMargin, s.horizontallyCentered, s.verticallyCentered, (long)s.horizontalPagination, (long)s.verticalPagination, s.scalingFactor);
        NSData *d = [Make(200, 100, NO) dataWithPDFInsideRect:NSMakeRect(0, 0, 200, 100)];
        Pages("data", (__bridge CFDataRef)d);
        Print("small", Make(200, 100, NO), @{});
        Print("flipped", Make(200, 100, YES), @{});
        Print("tall", Make(200, 1500, YES), @{});
        Print("wide", Make(1000, 100, YES), @{});
        Print("corner", Make(200, 100, YES), @{ NSPrintHorizontallyCentered: @NO, NSPrintVerticallyCentered: @NO });
        Print("fit", Make(1000, 100, YES), @{ NSPrintHorizontalPagination: @(NSPrintingPaginationModeFit) });
        Blocks *o = Make(200, 300, YES); o->ownPages = YES;
        Print("own", o, @{});
    }
    return 0;
}
