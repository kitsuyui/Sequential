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
#import "PGDelayedPerforming.h"
#import "PGFoundationAdditions.h"
#import <objc/message.h>
#import <objc/runtime.h>
#include <string.h>

// Each run loop owns its timers. The target's weak table only indexes pending
// requests for cancellation, including when a caller invalidates a timer directly.
@interface PGDelayedRequest : NSObject
@property (nonatomic, weak) id target;
@property (nonatomic, strong) id retainedTarget;
@property (nonatomic) SEL selector;
@property (nonatomic, strong) id argument;
@property (nonatomic) PGDelayedPerformingOptions options;
@property (nonatomic, weak) NSTimer *timer;
@end

@implementation PGDelayedRequest

- (void)fire:(NSTimer *)timer
{
	id const target = _target;
	if(!target) {
		[timer invalidate];
		return;
	}
	// The viewer schedules only void methods with zero or one object argument.
	if(strchr(sel_getName(_selector), ':'))
		((void (*)(id, SEL, id))objc_msgSend)(target, _selector, _argument);
	else
		((void (*)(id, SEL))objc_msgSend)(target, _selector);
}

- (BOOL)matchesSelector:(SEL)selector object:(id)object
{
	return selector == _selector && (object == _argument ||
		(!(_options & PGCompareArgumentPointer) && PGEqualObjects(object, _argument)));
}

@end

static char PGDelayedRequestsKey;

@implementation NSObject(PGDelayedPerforming)

- (NSTimer *)PG_performSelector:(SEL)aSel withObject:(id)anArgument fireDate:(NSDate *)date interval:(NSTimeInterval)interval options:(PGDelayedPerformingOptions)opts
{
	return [self PG_performSelector:aSel withObject:anArgument fireDate:date interval:interval options:opts mode:NSRunLoopCommonModes];
}

- (NSTimer *)PG_performSelector:(SEL)aSel withObject:(id)anArgument fireDate:(NSDate *)date interval:(NSTimeInterval)interval options:(PGDelayedPerformingOptions)opts mode:(NSString *)mode
{
	NSParameterAssert(interval >= 0.0);
	PGDelayedRequest *request = [PGDelayedRequest new];
	request.target = self;
	if(opts & PGRetainTarget) request.retainedTarget = self;
	request.selector = aSel;
	request.argument = anArgument;
	request.options = opts;
	NSTimer *timer = [[NSTimer alloc] initWithFireDate:date ?: [NSDate dateWithTimeIntervalSinceNow:interval]
											interval:interval
											  target:request
											selector:@selector(fire:)
											userInfo:nil
											 repeats:(opts & PGRepeatOnInterval) && interval > 0.0];
	request.timer = timer;
	NSHashTable *requests = objc_getAssociatedObject(self, &PGDelayedRequestsKey);
	if(!requests) {
		requests = [NSHashTable weakObjectsHashTable];
		objc_setAssociatedObject(self, &PGDelayedRequestsKey, requests, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
	}
	[requests addObject:request];
	[NSRunLoop.currentRunLoop addTimer:timer forMode:mode];
	return timer;
}

- (void)PG_cancelPreviousPerformRequests
{
	NSHashTable *requests = objc_getAssociatedObject(self, &PGDelayedRequestsKey);
	for(PGDelayedRequest *request in requests.allObjects)
		[request.timer invalidate];
}

- (void)PG_cancelPreviousPerformRequestsWithSelector:(SEL)aSel object:(id)anArgument
{
	NSHashTable *requests = objc_getAssociatedObject(self, &PGDelayedRequestsKey);
	for(PGDelayedRequest *request in requests.allObjects)
		if([request matchesSelector:aSel object:anArgument])
			[request.timer invalidate];
}

@end
