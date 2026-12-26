/* Copyright © 2007-2009, The Sequential Project
All rights reserved.

Redistribution and use in source and binary forms, with or without
modification, are permitted provided that the following conditions are met:
    * Redistributions of source code must retain the above copyright
      notice, this list of conditions and the following disclaimer.
    * Redistributions in binary form must reproduce the above copyright
      notice, this list of conditions and the following disclaimer in the
      documentation and/or other materials provided with the distribution.
    * Neither the name of the the Sequential Project nor the
      names of its contributors may be used to endorse or promote products
      derived from this software without specific prior written permission.

THIS SOFTWARE IS PROVIDED BY THE SEQUENTIAL PROJECT ''AS IS'' AND ANY
EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE IMPLIED
WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE ARE
DISCLAIMED. IN NO EVENT SHALL THE SEQUENTIAL PROJECT BE LIABLE FOR ANY
DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR CONSEQUENTIAL DAMAGES
(INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS OR SERVICES;
LOSS OF USE, DATA, OR PROFITS; OR BUSINESS INTERRUPTION) HOWEVER CAUSED AND
ON ANY THEORY OF LIABILITY, WHETHER IN CONTRACT, STRICT LIABILITY, OR TORT
(INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY OUT OF THE USE OF THIS
SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE. */
#import "PGFullscreenController.h"

// Views
#import "PGFullscreenWindow.h"

// Controllers
#import "PGDocumentController.h"
#import "PGPreferenceWindowController.h"

// Other Sources
#import "PGAppKitAdditions.h"
#import "PGDelayedPerforming.h"
#import "PGFoundationAdditions.h"

// Models
#import "PGDocument.h"

// Keep the Dock and menu bar accessible at the screen edges.
static const NSApplicationPresentationOptions PGFullscreenPresentationOptions =
	NSApplicationPresentationAutoHideDock | NSApplicationPresentationAutoHideMenuBar;

@interface PGFullscreenController ()

@property (nonatomic, assign) BOOL isExitingFullscreen;
@property (nonatomic, strong) NSMutableArray *shieldWindows;
@property (nonatomic) NSApplicationPresentationOptions savedPresentationOptions;
@property (nonatomic) BOOL hasSavedPresentationOptions;

- (void)_updatePresentationOnMainScreen:(BOOL)mainScreen dimOtherScreens:(BOOL)dim;
- (void)_setMenuBarHidden:(BOOL)hidden delayed:(BOOL)delayed;
- (void)_hideMenuBar;
- (void)_restorePresentationOptions;

@end

//	MARK: -
@implementation PGFullscreenController

//	MARK: +PGFullscreenController

+ (PGFullscreenController*)sharedFullscreenController
{
	static PGFullscreenController *sharedFullscreenController = nil;
	if(!sharedFullscreenController) sharedFullscreenController = [[self alloc] init];
	return sharedFullscreenController;
}

//	MARK: - PGFullscreenController

- (void)prepareToExitFullscreen
{
	_isExitingFullscreen = YES;
	// Restore the usable screen area before positioning the document windows.
	[self _setMenuBarHidden:NO delayed:NO];
}

- (void)displayScreenDidChange:(NSNotification *)aNotif
{
	NSScreen *const screen = [[PGPreferenceWindowController sharedPrefController] displayScreen];
	[(PGFullscreenWindow *)self.window moveToScreen:screen];
	if(!self.window.keyWindow || _isExitingFullscreen) return;
	[self _updatePresentationOnMainScreen:screen == [NSScreen PG_mainScreen]
						  dimOtherScreens:[NSUserDefaults.standardUserDefaults boolForKey:PGDimOtherScreensKey]];
}

- (void)resizeToUseEntireScreen	//	2023/08/14 added
{
	[(PGFullscreenWindow *)self.window resizeToUseEntireScreen];
}

//	MARK: - PGFullscreenController(Private)

- (void)_updatePresentationOnMainScreen:(BOOL)mainScreen dimOtherScreens:(BOOL)dim
{
	// Setting presentationOptions can itself trigger a screen change. Apply
	// the same policy on that notification as when the viewer gained focus.
	[self _setMenuBarHidden:mainScreen || dim delayed:YES];
}
- (void)_setMenuBarHidden:(BOOL)hidden delayed:(BOOL)delayed
{
	// Coalesce focus changes between the viewer and its thumbnail panel.
	[self PG_cancelPreviousPerformRequestsWithSelector:@selector(_hideMenuBar) object:nil];
	[self PG_cancelPreviousPerformRequestsWithSelector:@selector(_restorePresentationOptions) object:nil];
	if(delayed) [self PG_performSelector:hidden ? @selector(_hideMenuBar) : @selector(_restorePresentationOptions)
							  withObject:nil fireDate:nil interval:0.0 options:0];
	else if(hidden) [self _hideMenuBar];
	else [self _restorePresentationOptions];
}
- (void)_hideMenuBar
{
	if(_isExitingFullscreen || _hasSavedPresentationOptions) return;
	_savedPresentationOptions = NSApp.presentationOptions;
	_hasSavedPresentationOptions = YES;
	NSApp.presentationOptions = PGFullscreenPresentationOptions;
}
- (void)_restorePresentationOptions
{
	if(!_hasSavedPresentationOptions) return;
	_hasSavedPresentationOptions = NO;
	// Another window may have taken over presentation while we were losing focus.
	if(NSApp.presentationOptions == PGFullscreenPresentationOptions)
		NSApp.presentationOptions = _savedPresentationOptions;
}

//	MARK: - PGDisplayController

- (BOOL)setActiveDocument:(PGDocument *)document closeIfAppropriate:(BOOL)flag
{
	if(document || _isExitingFullscreen) return [super setActiveDocument:document closeIfAppropriate:NO];
	if(!self.activeDocument) return NO;
	NSMutableArray *const docs = [[PGDocumentController sharedDocumentController].documents mutableCopy];
	PGDocument *const nextDoc = [[PGDocumentController sharedDocumentController] next:YES documentBeyond:self.activeDocument];
	[docs removeObjectIdenticalTo:self.activeDocument];
	[super setActiveDocument:nextDoc closeIfAppropriate:NO]; // PGDocumentController knows when to close us, so don't close ourselves.
	return NO;
}
- (NSWindow *)windowForSheet
{
	return nil;
}

//	MARK: - PGDisplayController(PGThumbnailControllerCallbacks)

- (void)thumbnailPanelDidBecomeKey:(NSNotification *)aNotif
{
	[self windowDidBecomeKey:aNotif];
}
- (void)thumbnailPanelDidResignKey:(NSNotification *)aNotif
{
	[self windowDidResignKey:aNotif];
}

//	MARK: - NSWindowController

- (BOOL)shouldCascadeWindows
{
	return NO;
}
- (void)windowDidLoad
{
	NSWindow *const window = [[PGFullscreenWindow alloc] initWithScreen:[PGPreferenceWindowController.sharedPrefController displayScreen]];
	NSView *const content = self.window.contentView;
	[self.window setContentView:nil];
	window.contentView = content;
	window.delegate = self.window.delegate;
	window.hidesOnDeactivate = self.window.hidesOnDeactivate;
//	[window registerForDraggedTypes:[NSArray arrayWithObjects:NSFilenamesPboardType, NSPasteboardTypeURL, nil]];
	[window registerForDraggedTypes:@[NSPasteboardTypeFileURL, NSPasteboardTypeURL]];
	self.window = window;

	[super windowDidLoad];
}
- (void)close
{
	if(!_isExitingFullscreen) for(PGDocument *const doc in [PGDocumentController sharedDocumentController].documents) [doc close];
}

//	MARK: - NSObject

- (instancetype)init
{
	if((self = [super init])) {
		[[PGPreferenceWindowController sharedPrefController] PG_addObserver:self selector:@selector(displayScreenDidChange:) name:PGPreferenceWindowControllerDisplayScreenDidChangeNotification];
	}
	return self;
}
- (void)dealloc
{
	[self PG_cancelPreviousPerformRequests];
	[self _restorePresentationOptions];
	[self PG_removeObserver];
	[_shieldWindows makeObjectsPerformSelector:@selector(close)];
}

//	MARK: - <NSWindowDelegate>

- (void)windowDidBecomeMain:(NSNotification *)aNotif
{
	[super windowDidBecomeMain:aNotif];
	[NSCursor setHiddenUntilMouseMoves:YES];
}
- (void)windowDidResignMain:(NSNotification *)aNotif
{
	if(!_isExitingFullscreen) [super windowDidResignMain:aNotif];
}

- (void)windowDidBecomeKey:(NSNotification *)aNotif
{
	if(_isExitingFullscreen) return;
	BOOL const dim = [NSUserDefaults.standardUserDefaults boolForKey:PGDimOtherScreensKey];
	NSScreen *const displayScreen = [[PGPreferenceWindowController sharedPrefController] displayScreen];

	[self _updatePresentationOnMainScreen:displayScreen == [NSScreen PG_mainScreen] dimOtherScreens:dim];

	if(!dim) return;
	[_shieldWindows makeObjectsPerformSelector:@selector(close)];
	_shieldWindows = [NSMutableArray new];
	for(NSScreen *const screen in [NSScreen screens]) {
		if(displayScreen == screen) continue;
		NSWindow *const w = [[NSWindow alloc] initWithContentRect:screen.frame
		// Use borderless windows instead of CGSetDisplayTransferByFormula() so that
		// 1. the menu bar remains visible (if it's on a different screen), and
		// 2. the user can't click on things that can't be seen.
														styleMask:NSWindowStyleMaskBorderless
														  backing:NSBackingStoreBuffered
															defer:YES];
		[w setReleasedWhenClosed:NO];
		w.backgroundColor = [NSColor blackColor];
		[w setHasShadow:NO];
		w.level = NSFloatingWindowLevel - 1;
		[w orderFront:self];
		[_shieldWindows addObject:w];
	}
}
- (void)windowDidResignKey:(NSNotification *)aNotif
{
	if([[PGPreferenceWindowController sharedPrefController] displayScreen] != [NSScreen PG_mainScreen])
		return;
	[self _setMenuBarHidden:NO delayed:YES];
	[_shieldWindows makeObjectsPerformSelector:@selector(close)];
	_shieldWindows = nil;
}

//	MARK: - <PGDocumentWindowDelegate>

- (NSDragOperation)window:(PGDocumentWindow *)window dragOperationForInfo:(id<NSDraggingInfo>)info
{
	if(!(info.draggingSourceOperationMask & NSDragOperationGeneric)) return NSDragOperationNone;
	NSPasteboard *const pboard = info.draggingPasteboard;
	NSArray *const types = pboard.types;
	if([types containsObject:NSPasteboardTypeFileURL]) {
		return NSDragOperationGeneric;	//	2023/08/16 bugfix: no complex testing is now done
	} else if([types containsObject:NSPasteboardTypeURL]) {
		return [NSURL URLFromPasteboard:pboard] ? NSDragOperationGeneric : NSDragOperationNone;
	}
	return NSDragOperationNone;
}
- (BOOL)window:(PGDocumentWindow *)window performDragOperation:(id<NSDraggingInfo>)info
{
	NSPasteboard *const pboard = info.draggingPasteboard;
	NSArray *const types = pboard.types;
	if([types containsObject:NSPasteboardTypeFileURL])
		return !![[PGDocumentController sharedDocumentController] openDocumentWithContentsOfURL:[[[pboard propertyListForType:NSPasteboardTypeFileURL] lastObject] PG_fileURL] display:YES];
	else if([types containsObject:NSPasteboardTypeURL])
		return !![[PGDocumentController sharedDocumentController] openDocumentWithContentsOfURL:[NSURL URLFromPasteboard:pboard] display:YES];
	return NO;
}

//	MARK: - <PGFullscreenWindowDelegate>

- (void)closeWindowContent:(PGFullscreenWindow *)sender
{
	[self.activeDocument close];
}

@end
