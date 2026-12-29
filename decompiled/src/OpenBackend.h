/* OpenBackend: the part of this AppKit that talks to wsd (the "open" layer: Mach-O applications draw straight into the window server of pearOS).
 * The window server client is wsbsd's libwsclient (src/client.c, ipc.c, ...) compiled into this framework with -DWS_DARWIN_ON_BSD. */
#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>

@class NSWindow, NSView;
void OpenWindowOrderFront(NSWindow *w);
void OpenWindowOrderOut(NSWindow *w);
void OpenWindowMoved(NSWindow *w);		/* the frame origin changed: moves the window server window, if there is one */
void OpenWindowDisplay(NSWindow *w);
void OpenDrawViewTree(NSView *v, CGContextRef cg);
BOOL OpenWindowIsOnScreen(NSWindow *w);
void OpenWindowScheduleDisplay(NSWindow *w);		/* draws the window the next time the main run loop turns (once, however many views asked) */			/* draws the view tree into the buffer of the window and sends it to wsd */
void OpenRunLoop(void);				/* the event loop of NSApplication run */
NSWindow *OpenKeyWindow(void);
void OpenMenuBarShow(void);			/* the bar of the application: drawn into a window that stays off the screen and handed to the window server (SetMenuBars) */
void OpenMenuBarUpdate(void);			/* draws the bar again and hands it over when its titles moved */
int OpenMenuBarHandOver(NSWindow *w, const int32_t *brk, int n);	/* SetMenuBars with the window as the image; 0 when the window server took it */
void OpenWindowEnsure(NSWindow *w);			/* the window server window of an NSWindow, made if needed (not ordered in) */
CGFloat OpenScreenWidth(void);
CGFloat OpenScreenHeight(void);
