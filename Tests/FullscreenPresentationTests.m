#import "PGFullscreenController.h"
#import "PGDocumentController.h"
#import "PGPreferenceWindowController.h"
#import "PGThumbnailController.h"
#import "PGAppKitAdditions.h"
#include <assert.h>

// Exercise the same display policy on single-screen CI hosts without showing
// the opaque windows that normally cover the other displays.
@interface PGFullscreenController (PresentationTesting)
- (void)_updatePresentationOnMainScreen:(BOOL)mainScreen dimOtherScreens:(BOOL)dim;
@end

// Focus changes settle on the next turn, including a handoff to the thumbnail panel.
static void CheckAfterFocusChange(NSApplicationPresentationOptions expected)
{
	[NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];
	assert(NSApp.presentationOptions == expected);
}

static void CheckPresentation(NSApplicationPresentationOptions previous)
{
	NSApp.presentationOptions = previous;
	PGFullscreenController *viewer = [PGFullscreenController new];
	assert(viewer.window && !viewer.window.visible);
	NSNotification *focus = [NSNotification notificationWithName:NSWindowDidBecomeKeyNotification object:viewer.window];
	NSNotification *blur = [NSNotification notificationWithName:NSWindowDidResignKeyNotification object:viewer.window];
	NSApplicationPresentationOptions const hidden =
		NSApplicationPresentationAutoHideMenuBar | NSApplicationPresentationAutoHideDock;

	[viewer windowDidBecomeKey:focus];
	assert(NSApp.presentationOptions == previous);
	CheckAfterFocusChange(hidden);
	[viewer windowDidResignKey:blur];
	[viewer thumbnailPanelDidBecomeKey:focus];
	CheckAfterFocusChange(hidden);
	[viewer thumbnailPanelDidResignKey:blur];
	CheckAfterFocusChange(previous);

	[viewer windowDidBecomeKey:focus];
	CheckAfterFocusChange(hidden);
	[viewer _updatePresentationOnMainScreen:NO dimOtherScreens:NO];
	CheckAfterFocusChange(previous);
	[viewer _updatePresentationOnMainScreen:NO dimOtherScreens:YES];
	CheckAfterFocusChange(hidden);
	[viewer _updatePresentationOnMainScreen:NO dimOtherScreens:YES];
	CheckAfterFocusChange(hidden);
	[viewer prepareToExitFullscreen];
	assert(NSApp.presentationOptions == previous);
	[viewer windowDidBecomeKey:focus];
	CheckAfterFocusChange(previous);
	assert(!viewer.window.visible);
}

int main(void)
{
	@autoreleasepool {
		[NSApplication sharedApplication];
		// Keep the controller's optional dimming and notch windows offscreen.
		[NSUserDefaults.standardUserDefaults registerDefaults:@{
			PGDimOtherScreensKey: @NO, @"PGUseEntireScreenWhenInFullScreen": @YES
		}];
		[[PGPreferenceWindowController sharedPrefController] setDisplayScreen:[NSScreen PG_mainScreen]];
		NSApplicationPresentationOptions const original = NSApp.presentationOptions;
		CheckPresentation(NSApplicationPresentationDefault);
		CheckPresentation(NSApplicationPresentationAutoHideDock);

		// Exiting before the deferred hide must cancel it.
		NSApp.presentationOptions = NSApplicationPresentationDefault;
		PGFullscreenController *viewer = [PGFullscreenController new];
		NSNotification *focus = [NSNotification notificationWithName:NSWindowDidBecomeKeyNotification object:viewer.window];
		[viewer windowDidBecomeKey:focus];
		[viewer prepareToExitFullscreen];
		CheckAfterFocusChange(NSApplicationPresentationDefault);

		// An unrelated presentation change takes precedence over our saved state.
		viewer = [PGFullscreenController new];
		focus = [NSNotification notificationWithName:NSWindowDidBecomeKeyNotification object:viewer.window];
		[viewer windowDidBecomeKey:focus];
		CheckAfterFocusChange(NSApplicationPresentationAutoHideDock | NSApplicationPresentationAutoHideMenuBar);
		NSApp.presentationOptions = NSApplicationPresentationAutoHideDock;
		[viewer prepareToExitFullscreen];
		assert(NSApp.presentationOptions == NSApplicationPresentationAutoHideDock);
		NSApp.presentationOptions = original;
		puts("Fullscreen focus, thumbnail handoff and presentation restoration passed");
	}
	return 0;
}
