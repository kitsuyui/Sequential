#import "PGArchiveReader.h"
#import "XADMaster/XADArchive.h"
#import "XADMaster/CSMemoryHandle.h"
#import "XADMaster/XADPlatform.h"
#import "XADMaster/NSDateXAD.h"
#include <assert.h>

static NSString *parsedComment(NSData *metadata, NSString *existing)
{
	XADArchiveParser *parser = [XADArchiveParser new];
	NSMutableDictionary *entry = [NSMutableDictionary dictionary];
	entry[XADExtendedAttributesKey] = @{@"com.apple.metadata:kMDItemFinderComment": metadata};
	if(existing) entry[XADCommentKey] = [parser XADStringWithString:existing];
	[parser addEntryWithDictionary:entry];
	return [entry[XADCommentKey] string];
}

static void testArchiveMetadata(void)
{
	// ZIP and RAR timestamps use a DOS date and two-second increments.
	uint16_t date = ((2024 - 1980) << 9) | (2 << 5) | 29;
	uint16_t time = (23 << 11) | (59 << 5) | 29;
	NSISO8601DateFormatter *iso = [NSISO8601DateFormatter new];
	NSDate *utc = [NSDate XADDateWithMSDOSDate:date time:time timeZone:[NSTimeZone timeZoneForSecondsFromGMT:0]];
	NSDate *jst = [NSDate XADDateWithMSDOSDate:date time:time timeZone:[NSTimeZone timeZoneForSecondsFromGMT:9 * 3600]];
	assert([[iso stringFromDate:utc] isEqualToString:@"2024-02-29T23:59:58Z"]);
	assert([[iso stringFromDate:jst] isEqualToString:@"2024-02-29T14:59:58Z"]);

	for(NSNumber *format in @[@(NSPropertyListBinaryFormat_v1_0), @(NSPropertyListXMLFormat_v1_0)]) {
		NSData *data = [NSPropertyListSerialization dataWithPropertyList:@"表紙" format:format.unsignedIntegerValue options:0 error:NULL];
		assert([parsedComment(data, nil) isEqualToString:@"表紙"]);
		assert([parsedComment(data, @"Original") isEqualToString:@"Original"]);
	}
	assert(!parsedComment([@"<plist><string>" dataUsingEncoding:NSUTF8StringEncoding], nil));
	assert(!parsedComment([@"(one, two)" dataUsingEncoding:NSUTF8StringEncoding], nil));
	puts("Archive timestamps and Finder comment metadata passed");
}

// Inspect the event without sending it to Finder.
@interface XADPlatform (CommentTesting)
+ (NSAppleEventDescriptor *)commentEvent:(NSString *)comment forPath:(NSString *)path;
@end

static void testComment(XADArchive *archive, NSString *directory)
{
	assert(archive.numberOfEntries == 1);
	NSString *name = [archive nameOfEntry:0];
	assert([name isEqualToString:@"画像 #1%.bmp"]);
	XADString *value = [archive dataForkParserDictionaryForEntry:0][XADCommentKey];
	NSString *comment = [value string];
	assert([comment isEqualToString:@"表紙 #1"]);
	NSData *original = [NSData dataWithContentsOfFile:[directory stringByAppendingPathComponent:@"pages/1.bmp"]];
	NSData *data = PGReadArchiveEntry(archive, 0, original.length);
	assert([data isEqualToData:original]);

	NSString *path = [directory stringByAppendingPathComponent:name];
	assert(![XADPlatform commentEvent:comment forPath:path]);
	assert([data writeToFile:path options:NSDataWritingWithoutOverwriting error:NULL]);
	assert(![XADPlatform commentEvent:@"" forPath:path]);
	NSAppleEventDescriptor *event = [XADPlatform commentEvent:comment forPath:path];
	assert(event.eventClass == kAECoreSuite && event.eventID == kAESetData);
	assert([[event paramDescriptorForKeyword:keyAEData].stringValue isEqualToString:comment]);
	NSAppleEventDescriptor *property = [event paramDescriptorForKeyword:keyDirectObject];
	assert([property descriptorForKeyword:keyAEKeyData].typeCodeValue == 'comt');
	NSAppleEventDescriptor *file = [property descriptorForKeyword:keyAEContainer];
	NSURL *target = [file descriptorForKeyword:keyAEKeyData].fileURLValue;
	assert(target.isFileReferenceURL);

	// An already prepared event should follow a rename. Skip new links at the old path.
	NSFileManager *manager = NSFileManager.defaultManager;
	NSString *moved = [directory stringByAppendingPathComponent:@"moved.bmp"];
	assert([manager moveItemAtPath:path toPath:moved error:NULL]);
	NSURL *expected = [NSURL fileURLWithPath:moved].URLByResolvingSymlinksInPath;
	assert([target.filePathURL.URLByResolvingSymlinksInPath isEqual:expected]);
	assert([manager createSymbolicLinkAtPath:path withDestinationPath:moved error:NULL]);
	assert(![XADPlatform commentEvent:comment forPath:path]);
}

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
		} else if(!strcmp(argv[1], "comment")) {
			testArchiveMetadata();
			testComment(archive, path.stringByDeletingLastPathComponent);
			puts("Archive comment and file reference checks passed");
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
