#import "ObjectTesting.h"
#import <Foundation/Foundation.h>

/* The format specifiers of a string in order, and whether it starts with
 * a mnemonic marker: a translation with others would crash or garble
 * the text it is formatted into. */
static NSArray *Placeholders(NSString *text)
{
  NSMutableArray *found = [NSMutableArray array];
  NSScanner *scanner = [NSScanner scannerWithString:text];

  [scanner setCharactersToBeSkipped:nil];
  if ([text hasPrefix:@"&"]) {
    [found addObject:@"&"];
  }
  while (![scanner isAtEnd]) {
    NSString *specifier = nil;

    [scanner scanUpToString:@"%" intoString:NULL];
    if ([scanner scanString:@"%" intoString:NULL]) {
      if ([scanner scanCharactersFromSet:[NSCharacterSet characterSetWithCharactersInString:@"@lu%"]
                              intoString:&specifier]) {
        [found addObject:specifier];
      }
    }
  }
  return found;
}

static NSDictionary *Table(NSString *language)
{
  NSString *path = [NSString stringWithFormat:@"../../%@.lproj/Localizable.strings", language];

  return [[NSString stringWithContentsOfFile:path] propertyListFromStringsFileFormat];
}

int main()
{
  NSAutoreleasePool *pool = [NSAutoreleasePool new];
  NSDictionary *english = Table(@"English");

  PASS([english count] > 100, "the English table loads");
  for (NSString *language in [NSArray arrayWithObjects:@"German", @"French",
                                     @"Spanish", @"Italian", @"Japanese", nil]) {
    NSDictionary *table = Table(language);
    NSMutableArray *missing = [NSMutableArray array];
    NSMutableArray *mismatched = [NSMutableArray array];

    for (NSString *key in english) {
      NSString *translation = [table objectForKey:key];

      /* Numbers such as the zoom percentages read the same everywhere. */
      if ([key hasSuffix:@"%"]) {
        continue;
      }
      if (translation == nil) {
        [missing addObject:key];
      } else if (![Placeholders(translation) isEqual:Placeholders(key)]) {
        [mismatched addObject:key];
      }
    }
    PASS_EQUAL(missing, [NSArray array],
               "%s translates every English string", [language UTF8String]);
    PASS_EQUAL(mismatched, [NSArray array],
               "%s keeps the format specifiers of every string", [language UTF8String]);
    for (NSString *key in table) {
      if ([english objectForKey:key] == nil) {
        [missing addObject:key];
      }
    }
    PASS_EQUAL(missing, [NSArray array],
               "%s has no strings TextEdit does not use", [language UTF8String]);
  }

  [pool release];
  return 0;
}
