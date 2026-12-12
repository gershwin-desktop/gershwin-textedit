#import "ObjectTesting.h"
#import <AppKit/AppKit.h>
#import "Preferences.h"

int main()
{
  NSAutoreleasePool *pool = [NSAutoreleasePool new];

  START_SET("plain text encoding")
  /* The preferences hold fonts, which need the application, which needs
   * a display. */
  NS_DURING
    {
      [NSApplication sharedApplication];
    }
  NS_HANDLER
    {
      SKIP("no display to run the application on")
    }
  NS_ENDHANDLER

  /* The preferences are read once, so the setting is made first. */
  [[NSUserDefaults standardUserDefaults] setInteger:UnknownStringEncoding
                                             forKey:PlainTextEncoding];
  PASS([Preferences plainTextEncoding] == NSUTF8StringEncoding,
       "plain text is UTF-8 while the preferred encoding is Default");
  END_SET("plain text encoding")

  [pool release];
  return 0;
}
