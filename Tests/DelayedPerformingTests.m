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
@end
@implementation Target
- (void)fire:(id)object { self.calls++; }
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
	@autoreleasepool {
		Target *target = [Target new];
		weakTarget = target;
		[target PG_performSelector:@selector(fire:) withObject:nil fireDate:nil interval:0.01 options:PGRetainTarget];
		target = nil;
	}
	assert(weakTarget && WaitUntil(^BOOL { return weakTarget.calls == 1; }));
	assert(WaitUntil(^BOOL { return !weakTarget; }));
	@autoreleasepool {
		Target *target = [Target new];
		weakTarget = target;
		NSTimer *const timer = [target PG_performSelector:@selector(fire:) withObject:nil fireDate:nil interval:0.05 options:0];
		target = nil;
		assert(!weakTarget);
		[timer invalidate];
	}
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
		CheckRepeatingCancellation();
		puts("Delayed performing one-shot, retention and cancellation passed");
	}
	return 0;
}
