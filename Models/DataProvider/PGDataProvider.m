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

#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>

#import "PGDataProvider.h"

// Models
#import "PGResourceIdentifier.h"
#import "PGResourceDataProvider.h"

// Other Sources
#import "PGFoundationAdditions.h"

@interface PGURLResponseDataProvider : PGDataProvider

- (instancetype)initWithURLResponse:(NSURLResponse *)response data:(NSData *)data NS_DESIGNATED_INITIALIZER;
- (instancetype)init NS_UNAVAILABLE;

@end

//	MARK: -
@implementation PGDataProvider

//	MARK: +PGDataProvider(PGDataProviderCreation)

+ (instancetype)providerWithResourceIdentifier:(PGResourceIdentifier *)ident displayableName:(NSString *)name
{
	for(NSString *const classString in [NSBundle bundleForClass:self].infoDictionary[@"PGDataProviderCustomizers"]) {
		Class const class = NSClassFromString(classString);
		if(![class respondsToSelector:@selector(customDataProviderWithResourceIdentifier:displayableName:)]) continue;
		PGDataProvider *const provider = [class customDataProviderWithResourceIdentifier:ident displayableName:name];
		if(provider) return provider;
	}
	return [[PGResourceDataProvider alloc] initWithResourceIdentifier:ident displayableName:name];
}
+ (instancetype)providerWithResourceIdentifier:(PGResourceIdentifier *)ident
{
	return [self providerWithResourceIdentifier:ident displayableName:nil];
}
+ (instancetype)providerWithURLResponse:(NSURLResponse *)response data:(NSData *)data
{
	for(NSString *const classString in [NSBundle bundleForClass:self].infoDictionary[@"PGDataProviderCustomizers"]) {
		Class const class = NSClassFromString(classString);
		if(![class respondsToSelector:@selector(customDataProviderWithURLResponse:data:)]) continue;
		PGDataProvider *const provider = [class customDataProviderWithURLResponse:response data:data];
		if(provider) return provider;
	}
	return [[PGURLResponseDataProvider alloc] initWithURLResponse:response data:data];
}

//	MARK: - PGDataProvider

- (PGResourceIdentifier *)identifier
{
	return nil;
}
- (NSURLResponse *)response
{
	return nil;
}

//	MARK: -

- (NSData *)data
{
	return nil;
}
- (uint64_t)dataByteSize
{
	@autoreleasepool {
		NSData *const fullData = self.data;
		if(!fullData)
			return 0;
		return (uint64_t) fullData.length;	//	widening cast so OK
	}
}
- (NSDate *)dateModified
{
	return nil;
}
- (NSDate *)dateCreated
{
	return nil;
}

//	MARK: -

- (NSString *)UTIType
{
	return nil;
}
- (NSString *)extension
{
	return nil;
}

//	MARK: -

- (BOOL)hasData
{
	@autoreleasepool {
		return !!self.data;
	}
}
- (NSData *)fourCCData
{
	NSData *fourCCData;
	@autoreleasepool {
		NSData *const fullData = self.data;
		fourCCData = fullData.length > 4 ? [fullData subdataWithRange:NSMakeRange(0, 4)] : nil;
	}
	return fourCCData;
}
- (UTType *)contentType
{
	OSType const code = self.typeCode;
	if(code == 'fold') return UTTypeFolder;

	NSString *const identifier = self.UTIType;
	UTType *type = identifier.length ? [UTType typeWithIdentifier:identifier] : nil;
	if(type) return type;
	NSString *const mime = self.MIMEType;
	if(mime.length) type = [UTType typeWithMIMEType:mime];
	if(!type && code)
		type = [UTType typeWithTag:PGOSTypeToStringQuoted(code, NO) tagClass:@"com.apple.ostype" conformingToType:UTTypeData];
	if(!type || type.dynamic) {
		NSString *const extension = self.extension;
		if(extension.length) type = [UTType typeWithFilenameExtension:extension] ?: type;
	}
	return type;
}
- (NSImage *)icon
{
	UTType *const type = self.contentType;
	return type ? [NSWorkspace.sharedWorkspace iconForContentType:type] : nil;
}
- (NSString *)kindString
{
	return self.contentType.localizedDescription;
}

//	MARK: - <NSCopying>

- (id)copyWithZone:(NSZone *)zone
{
	return self;
}

@end

//	MARK: -
@implementation PGURLResponseDataProvider

@synthesize response = _response;
@synthesize data = _data;

- (instancetype)initWithURLResponse:(NSURLResponse *)response data:(NSData *)data
{
	if((self = [super init])) {
		_response = [response copy];
		_data = [data copy];
	}
	return self;
}

//	MARK: - PGDataProvider

- (PGResourceIdentifier *)identifier
{
	return _response.URL.PG_resourceIdentifier;
}

//	MARK: -

- (NSString *)UTIType
{
	NSString *const mimeType = self.MIMEType;
	return mimeType ? [UTType typeWithMIMEType:mimeType].identifier : nil;
}
- (NSString *)MIMEType
{
	return _response.MIMEType;
}
- (NSString *)extension
{
	return _response.suggestedFilename.pathExtension.lowercaseString;
}

@end
