/*
 * stubs.m — minimal stand-ins for the AppKit externals NSResponder.m needs,
 * so the class can be compiled and tested without the rest of AppKit.
 * In the real build these come from AppKit itself.
 */
#import <Foundation/Foundation.h>

/* Count beeps so the test can assert on them. */
int gNSBeepCount = 0;
__attribute__((weak)) void NSBeep(void) { gNSBeepCount++; }   /* weak: the built /open/AppKit has src/NSBeep.m */

/* Record the last KVO dependency key registered. */
NSString *gLastKVODependencyKey = nil;
void _NSAddKeyValueDependency(id object, NSString *key)
{
    (void)object;
    gLastKVODependencyKey = key;
}

@interface NSKeyValueDependencyInfo : NSObject
- (instancetype)initWithOwner:(id)owner;
@end

@implementation NSKeyValueDependencyInfo
- (instancetype)initWithOwner:(id)owner { (void)owner; return [super init]; }
@end

/* AppKit normalises rects here (NaN/inf guard, negative size). Pass-through for
 * the test — the values used are already well-formed. */
#import <CoreGraphics/CoreGraphics.h>
CGRect _NSViewValidateRect(CGRect r) { return r; }

/* The window server side of NSWindow (OpenBackend.m in the built AppKit): no screen in the class tests. */
__attribute__((weak)) void OpenDrawViewTree(id view, CGContextRef cg) { (void)view; (void)cg; }
__attribute__((weak)) void OpenWindowDisplay(id w) { (void)w; }
__attribute__((weak)) int OpenWindowIsOnScreen(id w) { (void)w; return 0; }
__attribute__((weak)) void OpenWindowMoved(id w) { (void)w; }
__attribute__((weak)) void OpenWindowOrderFront(id w) { (void)w; }
__attribute__((weak)) void OpenWindowOrderOut(id w) { (void)w; }
__attribute__((weak)) void OpenWindowScheduleDisplay(id w) { (void)w; }
