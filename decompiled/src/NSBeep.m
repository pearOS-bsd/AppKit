/*
 * NSBeep.m — the alert sound. From the x86_64 AppKit of macOS 26.7: NSBeep
 * calls AudioServicesPlayAlertSound(kSystemSoundID_UserPreferredAlert) when the
 * alert type includes the sound (the default). The flashing screen of the other
 * alert type is not done.
 */
#import "NSSound.h"
#include <dlfcn.h>

void NSBeep(void)
{
    static void (*play)(uint32_t);
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        void *h = dlopen("/System/Library/Frameworks/AudioToolbox.framework/Versions/A/AudioToolbox", RTLD_LAZY);
        if (h) play = (void (*)(uint32_t))dlsym(h, "AudioServicesPlayAlertSound");
    });
    if (play) play(0x1000 /* kSystemSoundID_UserPreferredAlert */);
}
