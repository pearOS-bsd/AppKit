/* cgfill_probe: which CoreGraphics call turns 0.3 into 0x4c (Apple's NSColor path in a window bitmap) and which into 0x4d (ours)?  Runs on the macOS runners (Apple's CoreGraphics). */
#include <CoreGraphics/CoreGraphics.h>
#include <stdio.h>
#include <string.h>
static unsigned char px[4 * 4 * 4];
static CGContextRef mk(CGColorSpaceRef cs, CGBitmapInfo bi) { memset(px, 0, sizeof px); return CGBitmapContextCreate(px, 4, 4, 8, 16, cs, bi); }
static void show(const char *name) { printf("%s %02x%02x%02x%02x\n", name, px[0], px[1], px[2], px[3]); }
int main(void)
{
    CGColorSpaceRef spaces[4] = { CGColorSpaceCreateWithName(kCGColorSpaceSRGB), CGColorSpaceCreateDeviceRGB(), CGColorSpaceCreateWithName(kCGColorSpaceGenericRGB), CGColorSpaceCreateWithName(kCGColorSpaceDisplayP3) };
    const char *sn[4] = { "sRGB", "DeviceRGB", "GenericRGB", "P3" };
    CGBitmapInfo infos[2] = { (CGBitmapInfo)kCGImageAlphaPremultipliedFirst | kCGBitmapByteOrder32Little, (CGBitmapInfo)kCGImageAlphaPremultipliedLast };
    const char *in[2] = { "BGRA", "RGBA" };
    for (int s = 0; s < 4; s++) for (int b = 0; b < 2; b++) {
        char n[96];
        CGContextRef c = mk(spaces[s], infos[b]); if (!c) { printf("%s/%s nocontext\n", sn[s], in[b]); continue; }
        CGContextSetRGBFillColor(c, 0.2, 0.3, 0.4, 1); CGContextFillRect(c, CGRectMake(0, 0, 4, 4)); snprintf(n, sizeof n, "%s/%s SetRGBFillColor", sn[s], in[b]); show(n); CGContextRelease(c);
        for (int k = 0; k < 3; k++) {
            CGColorSpaceRef cs = k == 0 ? CGColorSpaceCreateDeviceRGB() : k == 1 ? CGColorSpaceCreateWithName(kCGColorSpaceSRGB) : CGColorSpaceCreateWithName(kCGColorSpaceGenericRGB);
            CGFloat comps[4] = { 0.2, 0.3, 0.4, 1 }; CGColorRef col = CGColorCreate(cs, comps);
            c = mk(spaces[s], infos[b]); CGContextSetFillColorWithColor(c, col); CGContextFillRect(c, CGRectMake(0, 0, 4, 4));
            snprintf(n, sizeof n, "%s/%s FillColor(%s)", sn[s], in[b], k == 0 ? "Device" : k == 1 ? "sRGB" : "Generic"); show(n);
            CGContextRelease(c); CGColorRelease(col); CGColorSpaceRelease(cs);
        }
    }
    return 0;
}
