#import "ObjectTesting.h"
#import <AppKit/AppKit.h>
#import "Controller.h"

static NSMenuItem *
addItem(NSMenu *menu, NSString *title, SEL action)
{
  NSMenuItem *item = (NSMenuItem *)[menu addItemWithTitle:title action:action keyEquivalent:@""];

  [item setTag:0];
  return item;
}

int main()
{
  NSAutoreleasePool *pool = [NSAutoreleasePool new];
  NSMenu *menu;
  NSMenuItem *show, *next, *previous, *selection, *jump;

  START_SET("Find menu")
  /* Menus need the application, which needs a display. */
  NS_DURING
    {
      [NSApplication sharedApplication];
    }
  NS_HANDLER
    {
      SKIP("no display to run the application on")
    }
  NS_ENDHANDLER

  menu = [[[NSMenu alloc] initWithTitle:@"Find"] autorelease];
  show = addItem(menu, @"Find Panel...", @selector(orderFrontFindPanel:));
  next = addItem(menu, @"Find Next", @selector(findNext:));
  previous = addItem(menu, @"Find Previous", @selector(findPrevious:));
  selection = addItem(menu, @"Enter Selection", @selector(enterSelection:));
  jump = addItem(menu, @"Jump To Selection", @selector(jumpToSelection:));

  [Controller setUpFindMenu:menu];

  PASS(sel_isEqual([show action], @selector(performFindPanelAction:))
       && [show tag] == NSFindPanelActionShowFindPanel
       && [[show title] isEqualToString:@"Find..."],
       "Find... shows the find panel");
  PASS(sel_isEqual([next action], @selector(performFindPanelAction:))
       && [next tag] == NSFindPanelActionNext,
       "Find Next finds forward");
  PASS(sel_isEqual([previous action], @selector(performFindPanelAction:))
       && [previous tag] == NSFindPanelActionPrevious
       && [[previous keyEquivalent] isEqualToString:@"G"],
       "Find Previous finds backward with Shift-Command-G");
  PASS(sel_isEqual([selection action], @selector(performFindPanelAction:))
       && [selection tag] == NSFindPanelActionSetFindString
       && [[selection title] isEqualToString:@"Use Selection for Find"],
       "Use Selection for Find sets the search string");
  PASS(sel_isEqual([jump action], @selector(centerSelectionInVisibleArea:))
       && [[jump title] isEqualToString:@"Jump to Selection"],
       "Jump to Selection scrolls the selection into view");
  END_SET("Find menu")

  [pool release];
  return 0;
}
