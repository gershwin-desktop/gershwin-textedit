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

  START_SET("legacy encoding of the first language")
  /* "Gr\xfc\xdfe" in Windows Latin 1 is not valid UTF-8. */
  NSData *latin = [NSData dataWithBytes:"Gr\xfc\xdf" "e" length:5];
  /* "nihon" in Shift-JIS. */
  NSData *sjis = [NSData dataWithBytes:"\x93\xfa\x96\x7b" length:4];
  NSString *text;

  /* GNUstep keeps the languages in a domain of their own. */
  [NSUserDefaults setUserLanguages:[NSArray arrayWithObject:@"German"]];
  PASS([Preferences legacyPlainTextEncoding] == NSWindowsCP1252StringEncoding,
       "German reads old files as Windows Latin 1");
  PASS([[[NSString alloc] initWithData:latin encoding:NSUTF8StringEncoding] autorelease] == nil,
       "the Latin 1 sample is not UTF-8");
  text = [[[NSString alloc] initWithData:latin
                                encoding:[Preferences legacyPlainTextEncoding]] autorelease];
  PASS_EQUAL(text, @"Gr\u00fc\u00dfe", "the umlauts come out right");

  [NSUserDefaults setUserLanguages:[NSArray arrayWithObject:@"Japanese"]];
  PASS([Preferences legacyPlainTextEncoding] == NSShiftJISStringEncoding,
       "Japanese reads old files as Shift-JIS");
  text = [[[NSString alloc] initWithData:sjis
                                encoding:[Preferences legacyPlainTextEncoding]] autorelease];
  PASS_EQUAL(text, @"\u65e5\u672c", "Shift-JIS decodes");

  [NSUserDefaults setUserLanguages:[NSArray arrayWithObject:@"Esperanto"]];
  PASS([Preferences legacyPlainTextEncoding] == UnknownStringEncoding,
       "a language without a code page tries nothing else");
  END_SET("legacy encoding of the first language")

  START_SET("open and print options")
  PASS([[Preferences objectForKey:IgnoreRichText] boolValue] == NO,
       "RTF files open as rich text unless asked otherwise");
  PASS([[Preferences objectForKey:PrintHeaderAndFooter] boolValue] == YES,
       "printouts have a header and footer unless asked otherwise");
  END_SET("open and print options")

  [pool release];
  return 0;
}
