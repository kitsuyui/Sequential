#import "PGArchiveReader.h"
#import "XADMaster/XADArchive.h"
#import "XADMaster/CSMemoryHandle.h"
#include <assert.h>

@interface InvalidChecksumStream : CSMemoryHandle
@end
@implementation InvalidChecksumStream
- (BOOL)hasChecksum { return YES; }
- (BOOL)isChecksumCorrect { return NO; }
@end

// Supply a stream whose size is unknown to the directory, as in streaming archives.
@interface SampleArchive : NSObject
@property NSData *payload;
@property off_t hint;
@property NSUInteger opens;
@property BOOL invalidChecksum;
@property BOOL unavailable;
@end

@implementation SampleArchive
- (int)numberOfEntries { return 1; }
- (off_t)representativeSizeOfEntry:(int)entry { return self.hint; }
- (CSHandle *)handleForEntry:(int)entry
{
	self.opens++;
	if(self.unavailable) return nil;
	if(self.invalidChecksum) return [[InvalidChecksumStream alloc] initWithData:self.payload];
	return [CSMemoryHandle memoryHandleForReadingData:self.payload];
}
@end

static void testLimits(void)
{
	SampleArchive *sample = [SampleArchive new];
	XADArchive *archive = (XADArchive *)sample;
	sample.payload = [NSMutableData dataWithLength:65537];
	sample.hint = -1;
	assert(!PGReadArchiveEntry(archive, 0, 65537));
	sample.hint = 65538;
	assert(!PGReadArchiveEntry(archive, 0, 65537));
	assert(!PGReadArchiveEntry(archive, 1, 65538));
	assert(!PGReadArchiveEntry(archive, -1, 65538));
	assert(sample.opens == 0);
	sample.hint = 0;
	assert(!PGReadArchiveEntry(archive, 0, 65536));
	assert([PGReadArchiveEntry(archive, 0, 65537) isEqualToData:sample.payload]);
	assert([PGReadArchiveEntry(archive, 0, 65538) isEqualToData:sample.payload]);
	sample.invalidChecksum = YES;
	assert(!PGReadArchiveEntry(archive, 0, 65537));
	sample.invalidChecksum = NO;
	sample.unavailable = YES;
	assert(!PGReadArchiveEntry(archive, 0, 65537));
	sample.unavailable = NO;
	sample.payload = [NSData data];
	assert([PGReadArchiveEntry(archive, 0, 0) isEqualToData:sample.payload]);
}

int main(int argc, const char **argv)
{
	@autoreleasepool {
		if(argc != 3) return 2;
		NSString *path = [NSString stringWithUTF8String:argv[2]];
		XADArchive *archive = [[XADArchive alloc] initWithFile:path delegate:nil error:NULL];
		assert(archive && archive.numberOfEntries > 0);
		if(!strcmp(argv[1], "test")) {
			testLimits();
			for(int i = 0; i < archive.numberOfEntries; i++) {
				NSData *reference = [archive contentsOfEntry:i];
				assert(reference);
				NSData *result = PGReadArchiveEntry(archive, i, reference.length);
				assert([result isEqualToData:reference]);
				if(reference.length) assert(!PGReadArchiveEntry(archive, i, reference.length - 1));
			}
			puts("Archive limits and byte comparisons passed");
		} else {
			// One measurement per process so the two paths have independent peak RSS.
			BOOL baseline = !strcmp(argv[1], "baseline");
			if(!baseline && strcmp(argv[1], "bounded")) return 2;
			NSData *data = baseline ? [archive contentsOfEntry:0] : PGReadArchiveEntry(archive, 0, 512U << 20);
			assert(data && data.length == [archive uncompressedSizeOfEntry:0]);
			printf("%zu bytes\n", (size_t)data.length);
		}
	}
	return 0;
}
