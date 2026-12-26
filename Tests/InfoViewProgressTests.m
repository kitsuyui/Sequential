// Check both the document fill and the per-folder marker offscreen.
#import <AppKit/AppKit.h>
#import "PGInfoView.h"

#include <assert.h>
#include <math.h>

@interface TestInfoView : PGInfoView
@property (nonatomic) BOOL invalidated;
@end

@implementation TestInfoView
- (void)setNeedsDisplay:(BOOL)needsDisplay
{
	if(needsDisplay) _invalidated = YES;
	[super setNeedsDisplay:needsDisplay];
}
@end

static NSBitmapImageRep *Render(PGInfoView *view, NSUInteger index)
{
	view.index = index;
	NSBitmapImageRep *bitmap = [[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL
		pixelsWide:NSWidth(view.bounds) pixelsHigh:NSHeight(view.bounds) bitsPerSample:8 samplesPerPixel:4 hasAlpha:YES
		isPlanar:NO colorSpaceName:NSDeviceRGBColorSpace bytesPerRow:0 bitsPerPixel:0];
	NSGraphicsContext *context = [NSGraphicsContext graphicsContextWithBitmapImageRep:bitmap];
	[NSGraphicsContext saveGraphicsState];
	[NSGraphicsContext setCurrentContext:context];
	[NSColor.clearColor set];
	NSRectFill(view.bounds);
	[view drawRect:view.bounds];
	[NSGraphicsContext restoreGraphicsState];
	return bitmap;
}

static NSIndexSet *ChangedPixels(NSBitmapImageRep *empty, NSBitmapImageRep *image)
{
	NSMutableIndexSet *changed = [NSMutableIndexSet indexSet];
	// Compare the center line to an empty bar so the accent color can vary.
	NSInteger const y = image.pixelsHigh / 2;
	for(NSInteger x = 0; x < image.pixelsWide; x++)
		if(![[empty colorAtX:x y:y] isEqual:[image colorAtX:x y:y]]) [changed addIndex:x];
	return changed;
}

static void CheckFill(PGInfoView *view, NSUInteger index, NSBitmapImageRep *empty, NSIndexSet *full)
{
	NSIndexSet *changed = ChangedPixels(empty, Render(view, index));
	// Allow for antialiasing at the two rounded ends.
	CGFloat const expected = (CGFloat)full.count * index / (view.count - 1);
	assert(fabs(changed.count - expected) <= 2);
	BOOL const rtl = view.originCorner == PGMaxXMinYCorner;
	NSUInteger const edge = rtl ? changed.lastIndex : changed.firstIndex;
	NSUInteger const fullEdge = rtl ? full.lastIndex : full.firstIndex;
	assert(labs((long)edge - (long)fullEdge) <= 1);
}

static NSIndexSet *MarkerPixels(PGInfoView *view, NSUInteger folderIndex, NSUInteger folderCount)
{
	view.index = 0;
	view.currentFolderIndex = 0;
	view.currentFolderCount = 0;
	NSBitmapImageRep *empty = Render(view, 0);
	view.currentFolderIndex = folderIndex;
	view.currentFolderCount = folderCount;
	return ChangedPixels(empty, Render(view, 0));
}

static CGFloat MarkerCenter(NSIndexSet *pixels)
{
	assert(pixels.count > 0);
	return (pixels.firstIndex + pixels.lastIndex) / 2.0;
}

static void CheckFolderMarkers(PGInfoView *leftToRight, PGInfoView *rightToLeft)
{
	// Model a folder and a nested folder separately; document progress stays empty.
	CGFloat const leftFolder = MarkerCenter(MarkerPixels(leftToRight, 1, 5));
	CGFloat const rightFolder = MarkerCenter(MarkerPixels(rightToLeft, 1, 5));
	CGFloat const leftNested = MarkerCenter(MarkerPixels(leftToRight, 2, 4));
	CGFloat const rightNested = MarkerCenter(MarkerPixels(rightToLeft, 2, 4));
	assert(leftFolder < leftNested);
	assert(rightFolder > rightNested);
	assert(fabs(leftFolder + rightFolder - NSWidth(leftToRight.bounds)) <= 2);
	assert(fabs(leftNested + rightNested - NSWidth(leftToRight.bounds)) <= 2);
}

static void CheckProgress(void)
{
	TestInfoView *leftToRight = nil;
	TestInfoView *rightToLeft = nil;
	for(PGRectCorner corner = PGMinXMinYCorner; corner <= PGMaxXMinYCorner; corner++) {
		TestInfoView *view = [[TestInfoView alloc] initWithFrame:NSMakeRect(0, 0, 140, 17)];
		view.count = 101;
		view.originCorner = corner;
		NSBitmapImageRep *empty = Render(view, 0);
		NSIndexSet *full = ChangedPixels(empty, Render(view, 100));
		assert(full.count >= 96 && full.count <= 102);
		CheckFill(view, 5, empty, full);
		CheckFill(view, 50, empty, full);

		view.invalidated = NO;
		view.originCorner = corner == PGMinXMinYCorner ? PGMaxXMinYCorner : PGMinXMinYCorner;
		assert(view.invalidated);
		view.originCorner = corner;
		if(corner == PGMinXMinYCorner) leftToRight = view;
		else rightToLeft = view;
	}
	CheckFolderMarkers(leftToRight, rightToLeft);
}

int main(void)
{
	@autoreleasepool {
		[NSApplication sharedApplication];
		for(NSAppearanceName name in @[NSAppearanceNameAqua, NSAppearanceNameDarkAqua])
			[[NSAppearance appearanceNamed:name] performAsCurrentDrawingAppearance:^{ CheckProgress(); }];
		puts("Info view progress fills from the reading edge in light and dark mode");
	}
	return 0;
}
