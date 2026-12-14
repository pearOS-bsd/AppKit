/* sound_play FILE|NAME [stop]: plays a sound with NSSound and NSBeep on a system with CoreAudio; prints what the calls answer and waits for the delegate.  (Built as a Mach-O program
 * against Apple's Foundation; not part of make test, which has no audio device.) */
#ifdef APPLE_APPKIT          /* the same program against the Mac's AppKit: the two outputs are compared (CI) */
#import <AppKit/AppKit.h>
#else
#import "../src/NSSound.h"
#endif
#include <unistd.h>

@interface Listener : NSObject <NSSoundDelegate> { @public int done; }
@end
@implementation Listener
- (void)sound:(NSSound *)sound didFinishPlaying:(BOOL)flag { fprintf(stdout, "didFinishPlaying:%d playing %d\n", flag, sound.isPlaying); done = 1; }
@end

int main(int argc, char **argv)
{
    @autoreleasepool {
        if (argc < 2) return 2;
        NSString *arg = [NSString stringWithUTF8String:argv[1]];
        if ([arg isEqualToString:@"beep"]) {
            NSBeep();
            sleep(3);
            fprintf(stdout, "beeped\n");
            return 0;
        }
        NSSound *s = [arg hasPrefix:@"/"] ? [[NSSound alloc] initWithContentsOfFile:arg byReference:YES] : [NSSound soundNamed:arg];
        if (!s) { fprintf(stdout, "no sound\n"); return 1; }
        Listener *l = [[Listener alloc] init];
        s.delegate = l;
        fprintf(stdout, "duration %.2f play %d", s.duration, [s play]);
        fprintf(stdout, " playing %d again %d\n", s.isPlaying, [s play]);
        if (argc > 2) {
            usleep(500000);
            fprintf(stdout, "pause %d resume %d stop %d\n", [s pause], [s resume], [s stop]);
        }
        for (int i = 0; i < 100 && !l->done; i++)
            [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.1]];
        fprintf(stdout, "done %d playing %d\n", l->done, s.isPlaying);
    }
    return 0;
}
