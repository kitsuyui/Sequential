// Link this test with the app objects so it exercises the real document,
// archive, image queue, notification and thumbnail paths without a window.
#import "PGDocument.h"
#import "PGNode.h"
#import "PGResourceIdentifier.h"
#import "PGResourceAdapter.h"
#import "PGContainerAdapter.h"
#include <assert.h>

static void waitUntil(BOOL (^ready)(void))
{
	NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:10];
	while(!ready()) {
		assert(deadline.timeIntervalSinceNow > 0);
		@autoreleasepool {
			[NSRunLoop.currentRunLoop runMode:NSDefaultRunLoopMode beforeDate:deadline];
		}
	}
}

static void checkPage(PGNode *node, NSOperationQueue *queue)
{
	__block NSImageRep *rep = nil;
	NSNotificationCenter *center = NSNotificationCenter.defaultCenter;
	id observer = [center addObserverForName:PGNodeReadyForViewingNotification object:node
		queue:nil usingBlock:^(NSNotification *note) {
			rep = note.userInfo[PGImageRepKey];
			assert(rep);
		}];
	[node becomeViewed];
	queue.suspended = NO;
	waitUntil(^BOOL{ return rep != nil; });
	assert(rep.pixelsWide == 2048 && rep.pixelsHigh == 1024);
	[center removeObserver:observer];
}

int main(int argc, const char **argv)
{
	@autoreleasepool {
		assert(argc == 2);
		[NSApplication sharedApplication];
		NSURL *URL = [NSURL fileURLWithPath:[NSString stringWithUTF8String:argv[1]]];
		PGDocument *doc = [[PGDocument alloc] initWithURL:URL];
		assert(doc.rootIdentifier.isFileIdentifier && doc.rootIdentifier.hasTarget);
		// Bookmark resolution can expand symlinks in the temporary directory.
		assert([doc.rootIdentifier.URL.URLByResolvingSymlinksInPath isEqual:URL.URLByResolvingSymlinksInPath]);
		doc.showsThumbnails = YES;
		PGContainerAdapter *root = (PGContainerAdapter *)doc.node.resourceAdapter;
		NSArray<PGNode *> *pages = root.sortedChildren;
		assert(pages.count >= 3 && root.viewableNodeCount == pages.count);
		NSOperationQueue *queue = [doc valueForKey:@"operationQueue"];
		// Force selection to arrive while the thumbnail request is outstanding.
		queue.suspended = YES;
		for(PGNode *page in pages) (void)page.thumbnail;
		assert(queue.operationCount == pages.count);
		checkPage(pages.firstObject, queue);
		waitUntil(^BOOL{
			for(PGNode *page in pages) if(!page.resourceAdapter.realThumbnail) return NO;
			return YES;
		});
		for(PGNode *page in pages) {
			NSSize size = page.resourceAdapter.realThumbnail.size;
			assert(size.width == 128 && size.height == 64);
		}
		checkPage(pages[1], nil);
		checkPage(pages[2], nil);
		checkPage(pages[1], nil);
		checkPage(pages[0], nil);
		puts("Thumbnail selection, full-resolution page reads and reverse navigation passed");
		// A thumbnail requested after a full page read must not hide the
		// cached page from a new selection.
		[pages[0].resourceAdapter invalidateThumbnail];
		checkPage(pages[0], nil);
		waitUntil(^BOOL{ return pages[0].resourceAdapter.realThumbnail != nil; });
		// Remote documents finish immediately without creating a web view or URL loader.
		assert(!NSClassFromString(@"PGHTMLAdapter") && !NSClassFromString(@"PGURLLoad"));
		PGDocument *remote = [[PGDocument alloc] initWithURL:[NSURL URLWithString:@"https://example.invalid/page.jpg"]];
		assert([remote.node.resourceAdapter.error.domain isEqual:PGNodeErrorDomain]);
		assert(remote.node.resourceAdapter.error.code == PGGenericError);
		puts("Unsupported remote document completed locally");
	}
	return 0;
}
