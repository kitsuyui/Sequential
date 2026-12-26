// Exercise delayed selector lifetime and cancellation behavior on the main run loop.
#import <AppKit/AppKit.h>
#import "PGDelayedPerforming.h"

#include <assert.h>

static BOOL WaitUntil(BOOL (^ready)(void))
{
	NSDate *const deadline = [NSDate dateWithTimeIntervalSinceNow:0.5];
	while(!ready() && deadline.timeIntervalSinceNow > 0.0)
		@autoreleasepool {
			[NSRunLoop.currentRunLoop runMode:NSDefaultRunLoopMode beforeDate:deadline];
		}
	return ready();
}

@interface Target : NSObject
@property (nonatomic) NSUInteger calls;
@property (nonatomic, copy) void (^onFire)(void);
@end
@implementation Target
- (void)tick { self.calls++; if(self.onFire) self.onFire(); }
- (void)fire:(id)object { [self tick]; }
@end

static void CheckOneShotAndCancellation(void)
{
	Target *target = [Target new];
	[target PG_performSelector:@selector(fire:) withObject:nil fireDate:nil interval:0.01 options:0];
	assert(WaitUntil(^BOOL { return target.calls == 1; }));
	NSTimer *const kept = [target PG_performSelector:@selector(fire:) withObject:@"kept" fireDate:nil interval:0.01 options:0];
	NSTimer *const cancelled = [target PG_performSelector:@selector(fire:) withObject:@"cancelled" fireDate:nil interval:0.05 options:0];
	[target PG_cancelPreviousPerformRequestsWithSelector:@selector(fire:) object:@"cancelled"];
	assert(kept.valid && !cancelled.valid);
	assert(WaitUntil(^BOOL { return target.calls == 2; }));
	[target PG_cancelPreviousPerformRequests];
	assert(!kept.valid);
}

static void CheckTargetRetention(void)
{
	__weak Target *weakTarget;
	__block BOOL fired = NO;
	@autoreleasepool {
		Target *target = [Target new];
		weakTarget = target;
		target.onFire = ^{ fired = YES; };
		[target PG_performSelector:@selector(tick) withObject:nil fireDate:nil interval:0.01 options:PGRetainTarget];
		target = nil;
		assert(weakTarget);
	}
	assert(WaitUntil(^BOOL { return fired; }));
	assert(WaitUntil(^BOOL { return !weakTarget; }));
	NSTimer *timer;
	@autoreleasepool {
		Target *target = [Target new];
		weakTarget = target;
		timer = [target PG_performSelector:@selector(tick) withObject:nil fireDate:nil interval:0.01 options:PGRepeatOnInterval];
		target = nil;
		assert(!weakTarget);
	}
	assert(WaitUntil(^BOOL { return !timer.valid; }));
}

static void CheckArgumentMatchingAndRunLoopMode(void)
{
	Target *target = [Target new];
	NSMutableString *argument = [@"same" mutableCopy];
	NSMutableString *other = [argument mutableCopy];
	NSTimer *equal = [target PG_performSelector:@selector(fire:) withObject:argument fireDate:nil interval:1 options:0];
	NSTimer *identical = [target PG_performSelector:@selector(fire:) withObject:argument fireDate:nil interval:1 options:PGCompareArgumentPointer];
	[target PG_cancelPreviousPerformRequestsWithSelector:@selector(fire:) object:other];
	assert(!equal.valid && identical.valid);
	[target PG_cancelPreviousPerformRequestsWithSelector:@selector(fire:) object:argument];
	assert(!identical.valid);

	NSString *mode = @"TestMode";
	NSTimer *timer = [target PG_performSelector:@selector(tick) withObject:nil fireDate:NSDate.date interval:0 options:0 mode:mode];
	[NSRunLoop.currentRunLoop runMode:NSDefaultRunLoopMode beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.01]];
	assert(target.calls == 0 && timer.valid);
	[NSRunLoop.currentRunLoop runMode:mode beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.5]];
	assert(target.calls == 1 && !timer.valid);
}

static void CheckRepeatingCancellation(void)
{
	Target *target = [Target new];
	NSTimer *const timer = [target PG_performSelector:@selector(fire:) withObject:nil fireDate:nil interval:0.01 options:PGRetainTarget | PGRepeatOnInterval];
	assert(WaitUntil(^BOOL { return target.calls >= 2; }));
	[target PG_cancelPreviousPerformRequests];
	assert(!timer.valid);
}

int main(void)
{
	@autoreleasepool {
		[NSApplication sharedApplication];
		CheckOneShotAndCancellation();
		CheckTargetRetention();
		CheckArgumentMatchingAndRunLoopMode();
		CheckRepeatingCancellation();
		puts("Delayed performing one-shot, retention and cancellation passed");
	}
	return 0;
}
