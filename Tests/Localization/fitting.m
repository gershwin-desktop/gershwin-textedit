#import "ObjectTesting.h"
#import <AppKit/AppKit.h>
#import "Localization.h"

static NSTextField *Label(NSString *text, NSRect frame)
{
  NSTextField *label = [[[NSTextField alloc] initWithFrame:frame] autorelease];

  [label setEditable:NO];
  [label setStringValue:text];
  return label;
}

int main()
{
  NSAutoreleasePool *pool = [NSAutoreleasePool new];
  NSTextField *shortLabel, *longLabel, *field, *unit;
  CGFloat growth;

  START_SET("Fitting controls to translated text")
  /* Controls need the application, which needs a display. */
  NS_DURING
    {
      [NSApplication sharedApplication];
    }
  NS_HANDLER
    {
      SKIP("no display to run the application on")
    }
  NS_ENDHANDLER

  /* Two rows: a label, a field for a number, and a unit. */
  shortLabel = Label(@"W:", NSMakeRect(10, 30, 20, 19));
  longLabel = Label(@"A much longer label:", NSMakeRect(10, 5, 20, 19));
  field = [[[NSTextField alloc] initWithFrame:NSMakeRect(35, 30, 40, 21)] autorelease];
  unit = Label(@"lines", NSMakeRect(80, 30, 40, 19));

  growth = FitContentsToText([NSArray arrayWithObjects:shortLabel, longLabel, field, unit, nil], nil);

  PASS(NSWidth([longLabel frame]) >= [[longLabel cell] cellSize].width,
       "a label gets the width its text needs");
  PASS(NSWidth([shortLabel frame]) == NSWidth([longLabel frame]),
       "labels of one column share its width");
  PASS(NSMinX([shortLabel frame]) == 10, "the first column stays where it was");
  PASS(NSWidth([field frame]) == 40, "an editable field keeps its width");
  PASS(NSMinX([field frame]) - NSMaxX([longLabel frame]) == 5,
       "the next column keeps its gap");
  PASS(NSMinX([unit frame]) - NSMaxX([field frame]) == 5,
       "later columns move along");
  PASS(growth == NSMaxX([unit frame]) - 120, "the growth is what the row gained");

  growth = FitContentsToText([NSArray arrayWithObjects:shortLabel, longLabel, field, unit, nil], nil);
  PASS(growth == 0, "text that fits needs no room");
  END_SET("Fitting controls to translated text")

  [pool release];
  return 0;
}
