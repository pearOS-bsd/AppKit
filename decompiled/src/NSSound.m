/*
 * NSSound.m — 1:1 (core). Evidence ../evidence/sound:
 * volume 0x185730f98 ([self+0x48]), setVolume: 0x1851cf408 (clamp to [0,1] then
 * push to the player), loops 0x185730fb8 (flags @0x40 bit 0), isPlaying
 * 0x185730c14 (flags bit 1), name 0x18506ad54 ([self+0x10]).
 *
 * From the x86_64 AppKit of macOS 26.7: the player is NSAVAudioPlayerSoundEngine,
 * a wrapper of AVAudioPlayer. play asks the player, then marks the sound and
 * keeps it alive; pause and resume do nothing unless it is playing; stop tells
 * the delegate didFinishPlaying:NO and rewinds; a finished sound does the same
 * with the player's flag. _searchForSoundNamed: looks in the application's
 * resources, then AppKit's, then the Sounds folder of every Library domain.
 */
#import "NSSound.h"
#include <dlfcn.h>

enum : uint8_t { NSSoundFlagLoops = 0x1, NSSoundFlagPlaying = 0x2 };

/* the part of AVFAudio's class that is used; the class is looked up at run time */
@interface AVAudioPlayer : NSObject
- (instancetype)initWithContentsOfURL:(NSURL *)url error:(NSError **)error;
- (instancetype)initWithData:(NSData *)data error:(NSError **)error;
- (BOOL)play;
- (void)pause;
- (void)stop;
- (void)setVolume:(float)volume;
- (void)setNumberOfLoops:(NSInteger)count;
- (void)setDelegate:(id)delegate;
- (NSTimeInterval)duration;
- (NSTimeInterval)currentTime;
- (void)setCurrentTime:(NSTimeInterval)time;
@end

static Class NSSoundPlayerClass(void)
{
    static Class cls;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        cls = NSClassFromString(@"AVAudioPlayer");
        if (!cls) {
            dlopen("/System/Library/Frameworks/AVFoundation.framework/Versions/A/AVFoundation", RTLD_LAZY);
            cls = NSClassFromString(@"AVAudioPlayer");
        }
    });
    return cls;
}

static NSMutableDictionary<NSString *, NSSound *> *NSSoundNames(void)
{
    static NSMutableDictionary *names;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ names = [[NSMutableDictionary alloc] init]; });
    return names;
}

/* a playing sound stays alive until it finishes or is stopped */
static NSMutableArray<NSSound *> *NSSoundPlaying(void)
{
    static NSMutableArray *playing;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ playing = [[NSMutableArray alloc] init]; });
    return playing;
}

@implementation NSSound {
    NSString *_name;    /* 0x10 */
    NSURL *_url;
    NSData *_data;
    AVAudioPlayer *_player;
    uint8_t _flags;     /* 0x40 */
    float _volume;      /* 0x48 */
}
@synthesize delegate = _delegate;

- (instancetype)init
{
    self = [super init];
    if (self) _volume = 1.0f;
    return self;
}

- (instancetype)initWithContentsOfURL:(NSURL *)url data:(NSData *)data
{
    self = [self init];
    if (!self) return nil;
    Class cls = NSSoundPlayerClass();
    NSError *error = nil;
    if (url) _player = [[cls alloc] initWithContentsOfURL:url error:&error];
    else if (data) _player = [[cls alloc] initWithData:data error:&error];
    if (!_player) return nil;       /* a file that is not a sound */
    _url = url;
    _data = data;
    [_player setDelegate:self];
    return self;
}

- (instancetype)initWithContentsOfURL:(NSURL *)url byReference:(BOOL)byRef
{
    (void)byRef;
    return [self initWithContentsOfURL:url data:nil];
}

- (instancetype)initWithContentsOfFile:(NSString *)path byReference:(BOOL)byRef
{
    return [self initWithContentsOfURL:[NSURL fileURLWithPath:path] byReference:byRef];
}

- (instancetype)initWithData:(NSData *)data { return [self initWithContentsOfURL:nil data:data]; }

- (id)copyWithZone:(NSZone *)zone
{
    (void)zone;
    NSSound *copy = (_url || _data) ? [[[self class] alloc] initWithContentsOfURL:_url data:_data] : [[[self class] alloc] init];
    copy.volume = _volume;
    copy.loops = self.loops;
    return copy;
}

+ (NSSound *)soundNamed:(NSString *)name
{
    if (name.length == 0) return nil;
    @synchronized (NSSoundNames()) {
        NSSound *known = NSSoundNames()[name];
        if (known) return known;
    }

    NSString *base = name, *extension = name.pathExtension;
    NSArray *types = @[ @"aiff", @"aif", @"wav", @"caf", @"mp3", @"m4a", @"au", @"snd", @"aac" ];
    if (extension.length && [types containsObject:extension.lowercaseString]) {
        base = name.stringByDeletingPathExtension;
        types = @[ extension ];
    }

    NSMutableArray<NSString *> *paths = [NSMutableArray array];
    for (NSString *type in types) {
        NSString *path = [[NSBundle mainBundle] pathForResource:base ofType:type];
        if (path) [paths addObject:path];
    }
    for (NSString *library in NSSearchPathForDirectoriesInDomains(NSLibraryDirectory, NSAllDomainsMask, YES))
        for (NSString *type in types)
            [paths addObject:[[library stringByAppendingPathComponent:@"Sounds"] stringByAppendingPathComponent:[base stringByAppendingPathExtension:type]]];

    for (NSString *path in paths) {
        if (![[NSFileManager defaultManager] fileExistsAtPath:path]) continue;
        NSSound *sound = [[self alloc] initWithContentsOfFile:path byReference:YES];
        if (!sound) continue;
        [sound setName:name];
        return sound;
    }
    return nil;
}

- (NSString *)name { return _name; }
- (BOOL)setName:(NSString *)name
{
    @synchronized (NSSoundNames()) {
        if (name && NSSoundNames()[name] && NSSoundNames()[name] != self) return NO;
        if (_name) [NSSoundNames() removeObjectForKey:_name];
        _name = [name copy];
        if (_name) NSSoundNames()[_name] = self;
    }
    return YES;
}

- (float)volume { return _volume; }
- (void)setVolume:(float)volume
{
    if (volume < 0.0f) volume = 0.0f;   /* fcsel pl */
    if (volume > 1.0f) volume = 1.0f;   /* fcsel gt */
    _volume = volume;
    [_player setVolume:volume];
}

- (BOOL)loops { return (_flags & NSSoundFlagLoops) != 0; }
- (void)setLoops:(BOOL)loops
{
    _flags = (_flags & ~NSSoundFlagLoops) | (loops ? NSSoundFlagLoops : 0);
    [_player setNumberOfLoops:loops ? -1 : 0];
}

- (BOOL)isPlaying { return (_flags & NSSoundFlagPlaying) != 0; }
- (NSTimeInterval)duration { return _player ? [_player duration] : 0; }
- (NSTimeInterval)currentTime { return _player ? [_player currentTime] : 0; }
- (void)setCurrentTime:(NSTimeInterval)time { [_player setCurrentTime:time]; }

- (BOOL)play
{
    if (self.isPlaying || !_player) return NO;
    [_player setVolume:_volume];
    [_player setNumberOfLoops:self.loops ? -1 : 0];
    if (![_player play]) return NO;
    _flags |= NSSoundFlagPlaying;
    @synchronized (NSSoundPlaying()) { [NSSoundPlaying() addObject:self]; }
    return YES;
}

- (BOOL)pause
{
    if (!self.isPlaying) return NO;
    [_player pause];
    return YES;
}

- (BOOL)resume
{
    if (!self.isPlaying) return NO;
    return [_player play];
}

- (void)_finished:(BOOL)flag
{
    if (!self.isPlaying) return;
    NSSound *keep = self;           /* the list below holds the last reference */
    _flags &= ~NSSoundFlagPlaying;
    @synchronized (NSSoundPlaying()) { [NSSoundPlaying() removeObjectIdenticalTo:self]; }
    [_player setCurrentTime:0];
    id <NSSoundDelegate> delegate = self.delegate;
    if ([delegate respondsToSelector:@selector(sound:didFinishPlaying:)])
        [delegate sound:keep didFinishPlaying:flag];
}

- (BOOL)stop
{
    if (!self.isPlaying) return NO;
    [_player stop];
    [self _finished:NO];
    return YES;
}

- (void)audioPlayerDidFinishPlaying:(AVAudioPlayer *)player successfully:(BOOL)flag
{
    (void)player;
    [self _finished:flag];
}

@end
