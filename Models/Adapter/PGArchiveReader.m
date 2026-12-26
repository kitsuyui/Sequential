#import "PGArchiveReader.h"
// Keep the same warning boundary as PGArchiveAdapter for vendored headers.
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wnewline-eof"
#pragma clang diagnostic ignored "-Wsign-compare"
#import "XADMaster/XADArchive.h"
#pragma clang diagnostic pop

BOOL PGArchiveEntryFits(XADArchive *archive, int entry, NSUInteger limit)
{
	if(entry < 0 || entry >= archive.numberOfEntries) return NO;
	off_t const size = [archive representativeSizeOfEntry:entry];
	return size >= 0 && (uint64_t)size <= limit;
}

// Callers serialize access to each archive. A declared size is only a hint:
// some formats supply the compressed size or no size until EOF.
NSData *PGReadArchiveEntry(XADArchive *archive, int entry, NSUInteger limit)
{
	@try {
		if(!PGArchiveEntryFits(archive, entry, limit)) return nil;
		CSHandle *const handle = [archive handleForEntry:entry];
		if(!handle) return nil;

		// Reuse one buffer and keep the result instead of copying it at EOF.
		NSUInteger const hint = (NSUInteger)[archive representativeSizeOfEntry:entry];
		NSMutableData *const data = [NSMutableData dataWithCapacity:MIN(hint, 8U << 20)];
		uint8_t buffer[64 * 1024];
		for(;;) {
			NSUInteger const remaining = limit - data.length;
			// At the limit, probe one byte to distinguish EOF from overflow.
			int const request = remaining ? (int)MIN(remaining, sizeof(buffer)) : 1;
			int const count = [handle readAtMost:request toBuffer:buffer];
			if(count < 0 || count > request || (NSUInteger)count > remaining) return nil;
			if(!count) break;
			[data appendBytes:buffer length:(NSUInteger)count];
		}
		if(handle.hasChecksum && !handle.isChecksumCorrect) return nil;
		return data;
	} @catch(NSException *exception) {
		// XAD signals I/O and decompression failures with exceptions.
		return nil;
	}
}
