// autosave_probe.m - when does a document that autosaves in place get written: after an edit while the
// program runs, and at quit.  Prints the calls, with the seconds since the edit.
#import <Cocoa/Cocoa.h>

static NSDate *edited;

@interface Doc : NSDocument
@end
@implementation Doc
+ (BOOL)autosavesInPlace { return YES; }
- (BOOL)writeToURL:(NSURL *)url ofType:(NSString *)type error:(NSError **)error
{
    printf("write edited=%d\n", self.documentEdited);
    fprintf(stderr, "after %.1f s\n", -edited.timeIntervalSinceNow);
    return [[@"x" dataUsingEncoding:NSUTF8StringEncoding] writeToURL:url atomically:YES];
}
@end

int main(void)
{
    @autoreleasepool {
        setvbuf(stdout, NULL, _IONBF, 0);
        [NSApplication sharedApplication];
        NSString *path = [NSTemporaryDirectory() stringByAppendingPathComponent:@"autosave_probe.txt"];
        [@"old" writeToFile:path atomically:YES encoding:NSUTF8StringEncoding error:NULL];
        Doc *d = [[Doc alloc] init];
        d.fileURL = [NSURL fileURLWithPath:path];
        d.fileType = @"public.plain-text";
        [NSDocumentController.sharedDocumentController addDocument:d];
        printf("autosaves %d edited %d unautosaved %d\n", [Doc autosavesInPlace], d.documentEdited, d.hasUnautosavedChanges);
        [d updateChangeCount:NSChangeDone];
        edited = [NSDate date];
        printf("after change edited %d unautosaved %d\n", d.documentEdited, d.hasUnautosavedChanges);
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 40 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
            printf("end edited %d unautosaved %d\n", d.documentEdited, d.hasUnautosavedChanges);
            [d updateChangeCount:NSChangeDone];
            edited = [NSDate date];
            printf("quit\n");
            [NSApp terminate:nil];
        });
        [NSApp run];
    }
    return 0;
}
