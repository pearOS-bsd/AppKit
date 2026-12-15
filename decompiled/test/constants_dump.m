/* Prints the value of every data constant of names.tsv found in the process (the real AppKit, linked with -framework AppKit, or our dylib, opened with dlopen).
 *   constants_dump names.tsv [dylib]   > values.tsv       lines: NAME<TAB>string|double<TAB>value   (names the library does not export are left out) */
#import <Foundation/Foundation.h>
#import <dlfcn.h>
static NSString *Esc(NSString *s)
{
    NSMutableString *o = [NSMutableString string];
    for (NSUInteger i = 0; i < s.length; i++) { unichar c = [s characterAtIndex:i];
        if (c == '\\') [o appendString:@"\\\\"]; else if (c == '\n') [o appendString:@"\\n"]; else if (c == '\t') [o appendString:@"\\t"]; else if (c < 0x20 || c > 0x7e) [o appendFormat:@"\\u%04x", c]; else [o appendFormat:@"%C", c]; }
    return o;
}
int main(int argc, char **argv)
{
    @autoreleasepool {
        void *h = argc > 2 ? dlopen(argv[2], RTLD_NOW) : RTLD_DEFAULT;
        if (argc > 2 && !h) { fprintf(stderr, "dlopen %s: %s\n", argv[2], dlerror()); return 1; }
        NSString *list = [NSString stringWithContentsOfFile:[NSString stringWithUTF8String:argv[1]] encoding:NSUTF8StringEncoding error:NULL];
        for (NSString *line in [list componentsSeparatedByString:@"\n"]) {
            NSArray *f = [line componentsSeparatedByString:@"\t"]; if (f.count < 2) continue;
            void *p = dlsym(h, [f[0] UTF8String]); if (!p) continue;
            if ([f[1] isEqualToString:@"double"]) printf("%s\tdouble\t%.17g\n", [f[0] UTF8String], *(double *)p);
            else { id v = (__bridge id)*(void **)p; if (![v isKindOfClass:[NSString class]]) { printf("%s\tstring\t<not a string>\n", [f[0] UTF8String]); continue; }
                   printf("%s\tstring\t%s\n", [f[0] UTF8String], [Esc(v) UTF8String]); }
        }
    }
    return 0;
}
