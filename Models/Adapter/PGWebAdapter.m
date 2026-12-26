/* Copyright © 2007-2009, The Sequential Project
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
#import "PGWebAdapter.h"

// Models
#import "PGNode.h"
#import "PGResourceIdentifier.h"
#import "PGDataProvider.h"

@interface PGWebDataProvider : PGDataProvider
#if !__has_feature(objc_arc)
{
	@private
	PGResourceIdentifier *_identifier;
}
#endif

- (instancetype)initWithResourceIdentifier:(PGResourceIdentifier *)identifier NS_DESIGNATED_INITIALIZER;
- (instancetype)init NS_UNAVAILABLE;

@end

//	MARK: -

@implementation PGWebAdapter

//	MARK: +PGDataProviderCustomizing

+ (PGDataProvider *)customDataProviderWithResourceIdentifier:(PGResourceIdentifier *)ident displayableName:(NSString *)name
{
	// Keep mounted volumes and inline image data on their existing local paths.
	if(ident.isFileIdentifier || !ident.URL || [ident.URL.scheme.lowercaseString isEqual:@"data"]) return nil;
	return [[PGWebDataProvider alloc] initWithResourceIdentifier:ident];
}

- (void)load
{
	// The old URL loader never started a request. Finish the operation with a
	// localized error instead of leaving it and a favicon request pending.
	NSError *const unsupported = [NSError errorWithDomain:NSURLErrorDomain code:NSURLErrorUnsupportedURL userInfo:nil];
	self.error = [NSError errorWithDomain:PGNodeErrorDomain code:PGGenericError
					 userInfo:@{NSLocalizedDescriptionKey: unsupported.localizedDescription}];
	[self.node loadFinishedForAdapter:self];
}

@end

//	MARK: -
#if __has_feature(objc_arc)
@interface PGWebDataProvider ()
@property (nonatomic, strong) PGResourceIdentifier *identifierWDP;
@end
#endif

//	MARK: -
@implementation PGWebDataProvider

- (instancetype)initWithResourceIdentifier:(PGResourceIdentifier *)identifier
{
	if((self = [super init])) {
#if __has_feature(objc_arc)
		_identifierWDP = identifier;
#else
		_identifier = [identifier retain];
#endif
	}
	return self;
}

#if __has_feature(objc_arc)
- (PGResourceIdentifier *)identifier {
	return _identifierWDP;
}
#else
@synthesize identifier = _identifier;
#endif

//	MARK: - PGDataProvider(PGResourceAdapterLoading)

- (NSArray *)adapterClassesForNode:(PGNode *)node
{
	return @[[PGWebAdapter class]];
}

//	MARK: - NSObject

#if !__has_feature(objc_arc)
- (void)dealloc
{
	[_identifier release];
	[super dealloc];
}
#endif

@end
