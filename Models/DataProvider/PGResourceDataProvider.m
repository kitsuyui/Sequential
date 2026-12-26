/* Copyright © 2010, The Sequential Project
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

//
//  PGResourceDataProvider.m
//  Created 2023/10/22.
//
#import "PGResourceDataProvider.h"

// Models
#import "PGResourceIdentifier.h"

// Other Sources
#import "PGFoundationAdditions.h"

@interface PGResourceDataProvider ()

@property (nonatomic, strong) NSString *displayableName;

@end

@implementation PGResourceDataProvider

@synthesize identifier = _identifier;

- (instancetype)initWithResourceIdentifier:(PGResourceIdentifier *)ident displayableName:(NSString *)name
{
	if((self = [super init])) {
		_identifier = ident;
		_displayableName = [name copy];
	}
	return self;
}

- (id)valueForResourceKey:(NSURLResourceKey)key {
	id const prefetched = _resourceValues[key];	//	2026/12/08 added
	if(prefetched) return prefetched;
	NSError* error = nil;
	id value = nil;
	if(![_identifier.URL getResourceValue:&value forKey:key error:&error] || error)
		return nil;
	return value;
}

- (id)valueForFMAttributeName:(NSString *)name
{
	return _identifier.isFileIdentifier ? [[NSFileManager defaultManager] attributesOfItemAtPath:_identifier.URL.path error:NULL][name] : nil;
}

//	MARK: - PGDataProvider

- (NSString *)displayableName
{
//	return _displayableName ? _displayableName : [self valueForLSAttributeName:kLSItemDisplayName];
	return _displayableName ? _displayableName : [self valueForResourceKey:NSURLLocalizedNameKey];
}
- (NSData *)data
{
	return [NSData dataWithContentsOfURL:_identifier.URL
								 options:NSDataReadingMapped | NSDataReadingUncached
								   error:NULL];
}
- (uint64_t)dataByteSize
{
	if(_resourceValues) return [_resourceValues[NSURLFileSizeKey] unsignedLongLongValue];	//	2026/12/08 added (nil for folders)
	return (uint64_t) [[self valueForFMAttributeName:NSFileSize] unsignedLongValue];
}
- (NSData *)fourCCData	//	2026/10/28 added
{
	//	-[PGDataProvider fourCCData] gets the first bytes from -data which reads
	//	the entire file when it can't be memory-mapped (eg, on external volumes),
	//	which made opening a folder of large archives take minutes
	NSFileHandle *const handle = [NSFileHandle fileHandleForReadingFromURL:_identifier.URL error:NULL];
	if(!handle) return [super fourCCData];
	NSData *const data = [handle readDataUpToLength:5 error:NULL];
	[handle closeAndReturnError:NULL];
	return data.length > 4 ? [data subdataWithRange:NSMakeRange(0, 4)] : nil;
}

//	MARK: -

- (NSString *)UTIType
{
//	return [self valueForLSAttributeName:kLSItemContentType];
	return [self valueForResourceKey:NSURLTypeIdentifierKey];
}
- (NSString *)extension
{
//	return [[self valueForLSAttributeName:kLSItemExtension] lowercaseString];
	return _identifier.URL.pathExtension;
}

//	MARK: -

- (NSDate *)dateModified
{
	if(_resourceValues[NSURLContentModificationDateKey]) return _resourceValues[NSURLContentModificationDateKey];	//	2026/12/08 added
	return [self valueForFMAttributeName:NSFileModificationDate];
}
- (NSDate *)dateCreated
{
	if(_resourceValues[NSURLCreationDateKey]) return _resourceValues[NSURLCreationDateKey];	//	2026/12/08 added
	return [self valueForFMAttributeName:NSFileCreationDate];
}

//	MARK: -

- (BOOL)hasData
{
	if(_resourceValues[NSURLIsRegularFileKey]) return [_resourceValues[NSURLIsRegularFileKey] boolValue];	//	2026/12/08 added
	return PGEqualObjects([self valueForFMAttributeName:NSFileType], NSFileTypeRegular);
}
/* - (NSNumber *)dataLength
{	2023/09/17 deprecated
	return [self valueForFMAttributeName:NSFileSize];
} */
- (NSImage *)icon
{
	return [[NSWorkspace sharedWorkspace] iconForFile:_identifier.URL.path];
}

@end
