/*
 * NSBitmapImageRep.m — 1:1 (core). See NSBitmapImageRep.h for interface evidence.
 *
 * initWithCGImage: retains the CGImage and derives every metric from CoreGraphics:
 *   pixelsWide/High  <- CGImageGetWidth/Height            (and size in points)
 *   bitsPerSample    <- CGImageGetBitsPerComponent        (inherited ivar)
 *   bitsPerPixel     <- CGImageGetBitsPerPixel
 *   bytesPerRow      <- CGImageGetBytesPerRow
 *   samplesPerPixel  = bitsPerPixel / bitsPerSample
 *   hasAlpha         <- CGImageGetAlphaInfo (inherited)
 *   bitmapFormat     <- alpha-first / non-premultiplied / float flags
 * CGImage-backed reps are non-planar (numberOfPlanes 1). Data decoding and
 * planar buffers are stage2.
 */
#import "NSBitmapImageRep.h"

@implementation NSBitmapImageRep {
    CGImageRef _cgImage;
    NSInteger _bytesPerRow;
    NSInteger _bitsPerPixel;
    NSBitmapFormat _bitmapFormat;
    unsigned char *_data; BOOL _ownsData; NSInteger _spp; BOOL _planar;		/* raw buffer (initWithBitmapDataPlanes:...) */
}

- (instancetype)initWithBitmapDataPlanes:(unsigned char **)planes pixelsWide:(NSInteger)width pixelsHigh:(NSInteger)height bitsPerSample:(NSInteger)bps samplesPerPixel:(NSInteger)spp hasAlpha:(BOOL)alpha isPlanar:(BOOL)isPlanar colorSpaceName:(NSString *)colorSpaceName bytesPerRow:(NSInteger)rBytes bitsPerPixel:(NSInteger)pBits
{
    return [self initWithBitmapDataPlanes:planes pixelsWide:width pixelsHigh:height bitsPerSample:bps samplesPerPixel:spp hasAlpha:alpha isPlanar:isPlanar colorSpaceName:colorSpaceName bitmapFormat:0 bytesPerRow:rBytes bitsPerPixel:pBits];
}
- (instancetype)initWithBitmapDataPlanes:(unsigned char **)planes pixelsWide:(NSInteger)width pixelsHigh:(NSInteger)height bitsPerSample:(NSInteger)bps samplesPerPixel:(NSInteger)spp hasAlpha:(BOOL)alpha isPlanar:(BOOL)isPlanar colorSpaceName:(NSString *)colorSpaceName bitmapFormat:(NSBitmapFormat)fmt bytesPerRow:(NSInteger)rBytes bitsPerPixel:(NSInteger)pBits
{
    if (width < 0 || height < 0 || bps <= 0 || spp <= 0) return nil;
    self = [super init];
    if (!self) return nil;
    self.pixelsWide = width; self.pixelsHigh = height; self.size = CGSizeMake((CGFloat)width, (CGFloat)height);
    self.bitsPerSample = bps; self.alpha = alpha; self.opaque = !alpha; self.colorSpaceName = colorSpaceName;
    _spp = spp; _planar = isPlanar; _bitmapFormat = fmt;
    _bitsPerPixel = pBits ? pBits : (isPlanar ? bps : bps * spp);
    _bytesPerRow = rBytes ? rBytes : (width * _bitsPerPixel + 7) / 8;
    size_t n = (size_t)_bytesPerRow * (size_t)height * (isPlanar ? (size_t)spp : 1);
    if (planes && planes[0]) _data = planes[0];
    else { _data = calloc(n ? n : 1, 1); _ownsData = YES; }
    return self;
}
- (unsigned char *)bitmapData { return _data; }

- (instancetype)initWithCGImage:(CGImageRef)cgImage
{
    if (!cgImage) return nil;
    self = [super init];
    if (self) {
        _cgImage = (CGImageRef)CGImageRetain(cgImage);

        size_t w = CGImageGetWidth(cgImage), h = CGImageGetHeight(cgImage);
        self.pixelsWide = (NSInteger)w;
        self.pixelsHigh = (NSInteger)h;
        self.size = CGSizeMake((CGFloat)w, (CGFloat)h);
        self.bitsPerSample = (NSInteger)CGImageGetBitsPerComponent(cgImage);
        _bitsPerPixel = (NSInteger)CGImageGetBitsPerPixel(cgImage);
        _bytesPerRow = (NSInteger)CGImageGetBytesPerRow(cgImage);

        CGImageAlphaInfo alpha = CGImageGetAlphaInfo(cgImage);
        BOOL hasAlpha = !(alpha == kCGImageAlphaNone ||
                          alpha == kCGImageAlphaNoneSkipLast ||
                          alpha == kCGImageAlphaNoneSkipFirst);
        self.alpha = hasAlpha;
        self.opaque = !hasAlpha;

        CGBitmapInfo info = CGImageGetBitmapInfo(cgImage);
        NSBitmapFormat fmt = 0;
        if (alpha == kCGImageAlphaFirst || alpha == kCGImageAlphaPremultipliedFirst ||
            alpha == kCGImageAlphaNoneSkipFirst)
            fmt |= NSBitmapFormatAlphaFirst;
        if (alpha == kCGImageAlphaFirst || alpha == kCGImageAlphaLast)
            fmt |= NSBitmapFormatAlphaNonpremultiplied;
        if (info & kCGBitmapFloatComponents)
            fmt |= NSBitmapFormatFloatingPointSamples;
        _bitmapFormat = fmt;
    }
    return self;
}

- (void)dealloc { if (_cgImage) CGImageRelease(_cgImage); if (_ownsData) free(_data); }

/* a buffer-backed rep makes its image from the bytes when asked (8 bit RGBA, alpha last, premultiplied: the layout the cache rep of a view has) */
- (CGImageRef)CGImage
{
    if (_cgImage || !_data || _planar || self.bitsPerSample != 8 || _spp != 4 || _bitsPerPixel != 32) return _cgImage;
    CGColorSpaceRef cs = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    CGContextRef c = CGBitmapContextCreate(_data, (size_t)self.pixelsWide, (size_t)self.pixelsHigh, 8, (size_t)_bytesPerRow, cs, (CGBitmapInfo)kCGImageAlphaPremultipliedLast);
    CGColorSpaceRelease(cs);
    if (!c) return NULL;
    CGImageRef img = CGBitmapContextCreateImage(c); CGContextRelease(c);
    return img ? (CGImageRef)CFAutorelease(img) : NULL;
}
- (NSInteger)bitsPerPixel { return _bitsPerPixel; }
- (NSInteger)bytesPerRow { return _bytesPerRow; }
- (NSInteger)samplesPerPixel
{
    if (_spp) return _spp;
    NSInteger bps = self.bitsPerSample;
    return bps > 0 ? _bitsPerPixel / bps : 0;
}
- (NSInteger)bytesPerPlane { return _bytesPerRow * self.pixelsHigh; }
- (BOOL)isPlanar { return _planar; }           /* CGImage-backed reps are interleaved */
- (NSInteger)numberOfPlanes { return _planar ? _spp : 1; }
- (NSBitmapFormat)bitmapFormat { return _bitmapFormat; }

@end
