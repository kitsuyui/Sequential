#import "PGAboutBoxController.h"
#import "PGPreferenceWindowController.h"
#import "PGFoundationAdditions.h"
#import "PGDataProvider.h"
#include <assert.h>

@interface FolderProvider : PGDataProvider
@end

@implementation FolderProvider
- (OSType)typeCode { return 'fold'; }
@end

static void CheckFileTypes(void)
{
	for(NSString *code in @[@"JPEG", @"PNGf", @"fold", @"PDF ", @"Aé C"]) {
		NSString *quoted = [NSString stringWithFormat:@"'%@'", code];
		OSType type = PGOSTypeFromString(code);
		assert(type && type == PGOSTypeFromString(quoted));
		assert([PGOSTypeToStringQuoted(type, NO) isEqualToString:code]);
		assert([PGOSTypeToStringQuoted(type, YES) isEqualToString:quoted]);
	}
	assert(PGOSTypeFromString(@"JPEG") == 'JPEG');
	assert(!PGOSTypeFromString(nil) && !PGOSTypeFromString(@"bad"));
	NSURLResponse *response = [[NSURLResponse alloc] initWithURL:[NSURL fileURLWithPath:@"page.png"]
		MIMEType:@"image/png" expectedContentLength:0 textEncodingName:nil];
	PGDataProvider *provider = [PGDataProvider providerWithURLResponse:response data:NSData.data];
	assert(provider.icon && provider.kindString.length);
	assert([FolderProvider new].icon);
}

static void CheckPanels(void)
{
	NSWindow *about = PGAboutBoxController.sharedAboutBoxController.window;
	assert(about && !about.visible);
	[about layoutIfNeeded];
	NSSegmentedControl *panes = nil;
	for(NSToolbarItem *item in about.toolbar.items)
		if([item.view isKindOfClass:NSSegmentedControl.class])
			panes = (NSSegmentedControl *)item.view;
	assert(panes.segmentCount > 1);
	assert(panes.frame.size.width >= panes.intrinsicContentSize.width + 16);
	assert(panes.frame.size.height >= panes.intrinsicContentSize.height);

	NSColor *color = [NSColor colorWithSRGBRed:0.25 green:0.5 blue:0.75 alpha:1];
	NSData *data = [NSKeyedArchiver archivedDataWithRootObject:color requiringSecureCoding:YES error:NULL];
	assert(data);
	NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
	[defaults registerDefaults:@{@"PGBackgroundColorSource": @1, @"PGBackgroundColor": data}];
	PGPreferenceWindowController *prefs = [PGPreferenceWindowController sharedPrefController];
	assert(prefs.window && !prefs.window.visible);
	NSColorWell *well = [prefs valueForKey:@"customColorWell"];
	assert(well && [well.color isEqual:color] && [prefs.backgroundPatternColor isEqual:color]);
	NSDictionary *info = [well infoForBinding:NSValueBinding];
	NSString *name = info[NSOptionsKey][NSValueTransformerNameBindingOption];
	NSValueTransformer *transformer = [NSValueTransformer valueTransformerForName:name];
	assert([transformer isKindOfClass:NSSecureUnarchiveFromDataTransformer.class]);
	assert([[transformer.class allowedTopLevelClasses] isEqual:@[NSColor.class]]);
	NSData *saved = [transformer reverseTransformedValue:color];
	assert([[NSKeyedUnarchiver unarchivedObjectOfClass:NSColor.class fromData:saved error:NULL] isEqual:color]);
}

int main(void)
{
	@autoreleasepool {
		[NSApplication sharedApplication];
		CheckFileTypes();
		CheckPanels();
		puts("File types, About controls and background color preferences passed");
	}
	return 0;
}
