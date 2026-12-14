/*
 * NSSound.h — 1:1 reimplementation (core). NSObject.
 * Evidence ../evidence/sound: name @0x10, flags @0x40 (loops = bit 0, playing =
 * bit 1), volume @0x48 (float, clamped to [0,1]). The player is AVAudioPlayer,
 * as Apple's default engine (NSAVAudioPlayerSoundEngine) is a wrapper of it.
 */
#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@class NSSound;

@protocol NSSoundDelegate <NSObject>
@optional
- (void)sound:(NSSound *)sound didFinishPlaying:(BOOL)flag;
@end

@interface NSSound : NSObject <NSCopying>
+ (nullable NSSound *)soundNamed:(NSString *)name;
- (nullable instancetype)initWithContentsOfURL:(NSURL *)url byReference:(BOOL)byRef;
- (nullable instancetype)initWithContentsOfFile:(NSString *)path byReference:(BOOL)byRef;
- (nullable instancetype)initWithData:(NSData *)data;
- (BOOL)play;
- (BOOL)pause;
- (BOOL)resume;
- (BOOL)stop;
@property float volume;
@property BOOL loops;
@property (nullable, copy, readonly) NSString *name;
- (BOOL)setName:(nullable NSString *)name;
@property (getter=isPlaying, readonly) BOOL playing;
@property (readonly) NSTimeInterval duration;
@property NSTimeInterval currentTime;
@property (nullable, weak) id <NSSoundDelegate> delegate;
@end

/* the alert sound */
extern void NSBeep(void);

NS_ASSUME_NONNULL_END
