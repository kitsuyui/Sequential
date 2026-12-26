#import <Foundation/Foundation.h>

@class XADArchive;

BOOL PGArchiveEntryFits(XADArchive *archive, int entry, NSUInteger limit);
NSData *PGReadArchiveEntry(XADArchive *archive, int entry, NSUInteger limit);
