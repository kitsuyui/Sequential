#import "PGDisplayController.h"
#import "PGDocument.h"
#import "PGNode.h"
#import "PGResourceAdapter.h"
#import "PGContainerAdapter.h"
#import "image/PGImageView.h"
#include <assert.h>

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
}

int main(int argc, const char **argv)
{
	@autoreleasepool {
		assert(argc == 2);
		[NSApplication sharedApplication];
		NSURL *url = [NSURL fileURLWithPath:[NSString stringWithUTF8String:argv[1]]];
		PGDocument *document = [[PGDocument alloc] initWithURL:url];
		document.baseOrientation = PGUpright;
		document.showsInfo = NO;
		document.showsThumbnails = NO;
		NSArray<PGNode *> *pages = [(PGContainerAdapter *)document.node.resourceAdapter sortedChildren];
		assert(pages.count == 6);
		PGDisplayController *display = [[PGDisplayController alloc] init];
		assert(display.window && !display.window.visible && display.clipView);
		document.displayController = display;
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
		[display changeImageScaleFactor:@(-1)];
		assert(NSEqualSizes(image.size, NSMakeSize(1024, 512)));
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
		puts("Window loading, reading direction, navigation, zoom and rotation passed");
	}
	return 0;
}
