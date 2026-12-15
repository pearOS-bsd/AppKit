/* Prints the value of every data constant of names.tsv found in the process (the real AppKit, linked with -framework AppKit, or our dylib, opened with dlopen).
 *   constants_dump names.tsv [dylib]   > values.tsv       lines: NAME<TAB>string|double<TAB>value   (names the library does not export are left out) */
#import <Foundation/Foundation.h>
#import <dlfcn.h>
#import <mach/mach.h>
#import <mach/mach_vm.h>
extern int __CFConstantStringClassReference[];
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
        int nFound = 0, nNoAddr = 0, nNoSect = 0, nOut = 0, nAny = 0;
        NSString *list = [NSString stringWithContentsOfFile:[NSString stringWithUTF8String:argv[1]] encoding:NSUTF8StringEncoding error:NULL];
        for (NSString *line in [list componentsSeparatedByString:@"\n"]) {
            NSArray *f = [line componentsSeparatedByString:@"\t"]; if (f.count < 2) continue;
            void *p = dlsym(h, [f[0] UTF8String]); if (!p) continue;
            if ([f[1] isEqualToString:@"any"]) {   /* a name of the symbol table: it is a string constant when the pointer in it points to a literal string object (its first word is the class reference of the compiler's literals) */
                nFound++;
                uintptr_t a = (uintptr_t)*(void **)p & 0x00007fffffffffffULL;
                uintptr_t isa = 0; mach_vm_size_t got = 0;
                if (a < 0x1000 || mach_vm_read_overwrite(mach_task_self(), a, sizeof isa, (mach_vm_address_t)&isa, &got) != KERN_SUCCESS || got != sizeof isa) { nNoSect++; continue; }
                if ((isa & 0x00007fffffffffffULL) != (uintptr_t)&__CFConstantStringClassReference) { nOut++; continue; }
                nAny++;
                f = @[f[0], @"string"];
            }
            if ([f[1] isEqualToString:@"double"]) printf("%s\tdouble\t%.17g\n", [f[0] UTF8String], *(double *)p);
            else { id v = (__bridge id)*(void **)p; if (![v isKindOfClass:[NSString class]]) { printf("%s\tstring\t<not a string>\n", [f[0] UTF8String]); continue; }
                   printf("%s\tstring\t%s\n", [f[0] UTF8String], [Esc(v) UTF8String]); }
        }
        fprintf(stderr, "any: found %d, no address %d, no section %d, out of range %d, taken %d\n", nFound, nNoAddr, nNoSect, nOut, nAny);
    }
    return 0;
}
