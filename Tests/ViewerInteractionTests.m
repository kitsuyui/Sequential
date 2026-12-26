#import "PGDisplayController.h"
#import "PGDocument.h"
#import "PGNode.h"
#import "PGResourceIdentifier.h"
#import "PGResourceAdapter.h"
#import "PGContainerAdapter.h"
#import "PGInfoView.h"
#import "image/PGImageView.h"
#include <assert.h>

static void createPDF(NSURL *url)
{
	// Reuse the folder fixture's dimensions so all viewer assertions apply.
	assert(![NSFileManager.defaultManager fileExistsAtPath:url.path]);
	CGRect bounds = CGRectMake(0, 0, 2048, 1024);
	CGContextRef context = CGPDFContextCreateWithURL((__bridge CFURLRef)url, &bounds, NULL);
	assert(context);
	for(int i = 0; i < 6; ++i) {
		CGPDFContextBeginPage(context, NULL);
		CGContextSetRGBFillColor(context, 0.2, 0.6, i / 6.0, 1);
		CGContextFillRect(context, bounds);
		CGPDFContextEndPage(context);
	}
	CGPDFContextClose(context);
	CGContextRelease(context);
}

static void checkSelection(PGDisplayController *display, PGNode *page)
{
	NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:10];
	while(display.reading) {
		assert(deadline.timeIntervalSinceNow > 0);
		@autoreleasepool {
			[NSRunLoop.currentRunLoop runMode:NSDefaultRunLoopMode beforeDate:deadline];
		}
	}
	assert(display.activeNode == page && display.displayingImage);
	// A PDF shares a single image representation between all of its pages.
	PGImageView *view = (PGImageView *)display.clipView.documentView;
	if([view.rep isKindOfClass:NSPDFImageRep.class])
		assert(((NSPDFImageRep *)view.rep).currentPage == page.identifier.index);
}

static void checkPageOrder(PGDocument *document)
{
	// Equal-sized pages exercise the filename tie-breaker as well as name sorting.
	// For the same number, Finder places fewer leading zeros first.
	NSArray *ascending = @[@"画像1", @"画像01", @"画像001", @"画像2", @"画像10", @"画像11"];
	NSArray *descending = ascending.reverseObjectEnumerator.allObjects;
	PGContainerAdapter *root = (PGContainerAdapter *)document.node.resourceAdapter;
	PGSortOrder const orders[] = { PGSortByName, PGSortByName | PGSortDescendingMask,
		PGSortBySize, PGSortBySize | PGSortDescendingMask };
	for(NSUInteger i = 0; i < sizeof(orders) / sizeof(orders[0]); ++i) {
		document.sortOrder = orders[i];
		NSArray *expected = (orders[i] & PGSortDescendingMask) ? descending : ascending;
		NSMutableArray *actual = [NSMutableArray array];
		for(PGNode *page in root.sortedChildren)
			[actual addObject:page.identifier.displayName.stringByDeletingPathExtension];
		if(![actual isEqualToArray:expected])
			NSLog(@"Unexpected page order for %lu: %@, expected %@", (unsigned long)orders[i], actual, expected);
		assert([actual isEqualToArray:expected]);
	}
	document.sortOrder = PGSortByName;
	puts("Numeric page order and equal-size tie-breaks passed in both directions");
}

static void checkFolderProgress(PGDisplayController *display)
{
	// Each row gives the folder position and count for one page in document order.
	static const struct { NSUInteger index, count; } positions[] = {
		{ 0, 3 }, { 0, 2 }, { 1, 2 }, { 1, 3 }, { 2, 3 }
	};
	NSUInteger const last = sizeof(positions) / sizeof(positions[0]) - 1;
	PGInfoView *info = [display valueForKeyPath:@"infoPanel.contentView"];
	assert([info isKindOfClass:PGInfoView.class]);
	for(NSUInteger step = 0; step <= last * 2; ++step) {
		if(step > last) [display previousPage:nil];
		else if(step) [display nextPage:nil];
		checkSelection(display, display.activeNode);
		NSUInteger const page = step <= last ? step : last * 2 - step;
		assert(info.index == page);
		assert(info.currentFolderIndex == positions[page].index);
		assert(info.currentFolderCount == positions[page].count);
	}
}

int main(int argc, const char **argv)
{
	@autoreleasepool {
		assert(argc == 2);
		[NSApplication sharedApplication];
		NSURL *url = [NSURL fileURLWithPath:[NSString stringWithUTF8String:argv[1]]];
		BOOL const pdf = [url.pathExtension isEqualToString:@"pdf"];
		if(pdf) createPDF(url);
		PGDocument *document = [[PGDocument alloc] initWithURL:url];
		document.baseOrientation = PGUpright;
		document.showsInfo = NO;
		document.showsThumbnails = NO;
		BOOL const mixed = [url.lastPathComponent isEqualToString:@"mixed.cbz"];
		if(mixed) document.sortOrder = PGSortByName;
		if([url.lastPathComponent.stringByDeletingPathExtension isEqualToString:@"numbered"])
			checkPageOrder(document);
		PGDisplayController *display = [[PGDisplayController alloc] init];
		assert(display.window && !display.window.visible && display.clipView);
		document.displayController = display;
		if(mixed) {
			checkFolderProgress(display);
			assert(!display.window.visible);
			document.displayController = nil;
			puts("Document and folder progress passed across nested pages in both directions");
			return 0;
		}
		NSArray<PGNode *> *pages = [(PGContainerAdapter *)document.node.resourceAdapter sortedChildren];
		assert(pages.count == 6);
		checkSelection(display, pages.firstObject);
		for(PGReadingDirection direction = PGReadingDirectionLeftToRight; direction <= PGReadingDirectionRightToLeft; ++direction) {
			NSMenuItem *item = [[NSMenuItem alloc] init];
			item.tag = direction;
			[display changeReadingDirection:item];
			assert(document.readingDirection == direction);
			[display nextPage:nil];
			checkSelection(display, pages[1]);
			[display previousPage:nil];
			checkSelection(display, pages.firstObject);
			[display lastPage:nil];
			checkSelection(display, pages.lastObject);
			[display firstPage:nil];
			checkSelection(display, pages.firstObject);
		}
		PGImageView *image = (PGImageView *)display.clipView.documentView;
		assert([image isKindOfClass:PGImageView.class]);
		if(pdf) assert([image.rep isKindOfClass:NSPDFImageRep.class]);
		[display changeImageScaleFactor:@(-1)];
		assert(NSEqualSizes(image.size, NSMakeSize(1024, 512)));
		[display clipView:display.clipView magnifyBy:250];
		[display clipViewGestureDidEnd:display.clipView];
		[image stopAnimatedSizeTransition];
		assert(NSEqualSizes(image.bounds.size, NSMakeSize(1536, 768)));
		assert(image.orientation == PGUpright && image.rotationInDegrees == 0);
		[display changeImageScaleFactor:@0];
		assert(NSEqualSizes(image.size, NSMakeSize(2048, 1024)));
		NSMenuItem *rotate = [[NSMenuItem alloc] init];
		rotate.tag = PGRotated90CCW;
		[display changeOrientation:rotate];
		assert(NSEqualSizes(image.originalSize, NSMakeSize(1024, 2048)));
		[display revertOrientation:nil];
		assert(NSEqualSizes(image.originalSize, NSMakeSize(2048, 1024)));
		assert(!display.window.visible);
		document.displayController = nil;
		printf("%s: window loading, reading direction, navigation, zoom and rotation passed\n",
			url.lastPathComponent.UTF8String);
	}
	return 0;
}
