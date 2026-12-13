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
  [[NSUserDefaults standardUserDefaults] setInteger:UnknownStringEncoding
                                             forKey:PlainTextEncodingForOpening];
  PASS([Preferences plainTextEncoding] == NSUTF8StringEncoding,
       "plain text is saved as UTF-8 while Automatic");
  PASS([Preferences plainTextEncodingForOpening] == NSUTF8StringEncoding,
       "a file that is neither RTF nor marked opens as UTF-8 while Automatic");
  END_SET("plain text encoding")

  START_SET("open and print options")
  PASS([[Preferences objectForKey:IgnoreRichText] boolValue] == NO,
       "RTF files open as rich text unless asked otherwise");
  PASS([[Preferences objectForKey:PrintHeaderAndFooter] boolValue] == YES,
       "printouts have a header and footer unless asked otherwise");
  END_SET("open and print options")

  [pool release];
  return 0;
}
