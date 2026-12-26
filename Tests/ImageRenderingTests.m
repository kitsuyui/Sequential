// Check the real image view without relying on fonts, display profiles or golden files.
#import "image/PGImageView.h"
#include <assert.h>

static NSBitmapImageRep *Bitmap(NSInteger width, NSInteger height)
{
	return [[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL pixelsWide:width pixelsHigh:height
		bitsPerSample:8 samplesPerPixel:4 hasAlpha:YES isPlanar:NO colorSpaceName:NSDeviceRGBColorSpace
		bytesPerRow:0 bitsPerPixel:0];
}

static void CheckOrientation(NSBitmapImageRep *source, PGOrientation orientation, NSInteger scale,
							 const unsigned char expected[4])
{
	NSSize size = (orientation & PGRotated90CCW) ? NSMakeSize(48, 80) : NSMakeSize(80, 48);
	PGImageView *view = [[PGImageView alloc] initWithFrame:NSZeroRect];
	view.usesRoundedCorners = YES;
	[view setImageRep:source orientation:orientation size:size];
	assert(NSEqualSizes(view.bounds.size, size));
	NSBitmapImageRep *result = Bitmap(size.width * scale, size.height * scale);
	[NSGraphicsContext saveGraphicsState];
	NSGraphicsContext.currentContext = [NSGraphicsContext graphicsContextWithBitmapImageRep:result];
	CGContextScaleCTM(NSGraphicsContext.currentContext.CGContext, scale, scale);
	[view drawRect:view.bounds];
	[NSGraphicsContext restoreGraphicsState];

	// Sample well inside each quadrant, away from the interpolated edges.
	for(int i = 0; i < 4; ++i) {
		NSUInteger pixel[4];
		[result getPixel:pixel atX:result.pixelsWide * (i % 2 ? 3 : 1) / 4
			y:result.pixelsHigh * (i / 2 ? 3 : 1) / 4];
		assert(pixel[3] == 255);
		assert((pixel[0] > 128) + 2 * (pixel[1] > 128) == expected[i]);
	}
}

int main(void)
{
	@autoreleasepool {
		[NSApplication sharedApplication];
		NSBitmapImageRep *source = Bitmap(80, 48);
		for(int x = 0; x < 80; x++)
			for(int y = 0; y < 48; y++) {
				NSUInteger pixel[] = { x < 40 ? 0 : 255, y < 24 ? 0 : 255, 0, 255 };
				[source setPixel:pixel atX:x y:y];
			}
		for(NSInteger scale = 1; scale <= 2; scale++) {
			CheckOrientation(source, PGUpright, scale, (unsigned char[]){ 0, 1, 2, 3 });
			CheckOrientation(source, PGFlippedHorz, scale, (unsigned char[]){ 1, 0, 3, 2 });
			CheckOrientation(source, PGRotated90CW, scale, (unsigned char[]){ 2, 0, 3, 1 });
			CheckOrientation(source, PGRotated90CCW, scale, (unsigned char[]){ 1, 3, 0, 2 });
		}
		puts("Image orientation and horizontal flip passed at 1x and 2x");
	}
	return 0;
}
