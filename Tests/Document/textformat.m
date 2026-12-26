/*
 * Copyright (c) 2026 Simon Peter
 *
 * SPDX-License-Identifier: BSD-2-Clause
 */

#import <Foundation/Foundation.h>
#import "ObjectTesting.h"
#import "TextFormat.h"

static NSData *Bytes(const char *bytes)
{
  return [NSData dataWithBytes: bytes length: strlen(bytes)];
}

/* What opening in this encoding and saving untouched writes. */
static NSData *Again(const char *bytes, NSStringEncoding encoding)
{
  NSString *text = [[[NSString alloc] initWithData: Bytes(bytes)
                                          encoding: encoding] autorelease];
  TextLineEnding ending;

  text = TextWithLFLineEndings(text, &ending);
  return [TextWithLineEndings(text, ending) dataUsingEncoding: encoding];
}

static NSStringEncoding Read(const char *bytes, const char *type, NSString *path)
{
  return TextFileClassicEncoding(Bytes(bytes), type ? Bytes(type) : nil, path);
}

static BOOL IsMac(const char *bytes, const char *type, NSString *path)
{
  return Read(bytes, type, path) == NSMacOSRomanStringEncoding;
}

int main()
{
  NSAutoreleasePool *pool = [NSAutoreleasePool new];
  TextLineEnding ending;
  char all[256];
  int i, n = 0;

  for (i = 1; i < 256; i++)
    if (i != '\n')
      all[n++] = i;
  all[n] = 0;
  PASS_EQUAL(Again(all, NSMacOSRomanStringEncoding), Bytes(all),
             "every Mac OS Roman byte comes back");
  PASS_EQUAL(TextWithLFLineEndings(@"a\rb\r", &ending), @"a\nb\n", "CR is read as lines");
  PASS(ending == TextLineEndingCR, "and remembered");
  PASS_EQUAL(TextWithLFLineEndings(@"a\r\nb", &ending), @"a\nb", "so is CRLF");
  PASS(ending == TextLineEndingCRLF, "as CRLF");
  PASS_EQUAL(Again("a\rb\nc\r\n", NSUTF8StringEncoding), Bytes("a\rb\nc\r\n"),
             "mixed line ends are not touched");
  PASS_EQUAL(Again("a\r\nb\r\n", NSUTF8StringEncoding), Bytes("a\r\nb\r\n"),
             "CRLF stays");

  PASS(IsMac("Gr\x9f\r", nil, @"/a/x.txt"), "umlauts and CR");
  PASS(IsMac("plain\r", nil, @"/a/x"), "ASCII and CR");
  PASS(Read("Gr\xc3\xbc\n", "TEXTttxt", @"/a/x.txt") == 0,
       "UTF-8 is not, whatever its type says");
  PASS(Read("one line", "TEXTttxt", @"/a/x.txt") == 0,
       "a single ASCII line with a host name is host text");
  PASS(IsMac("one line", "TEXTttxt", @"/a/untitled"),
       "one without an extension and of type TEXT is not");
  PASS(IsMac("caf\x8e", "TEXTttxt", @"/a/x.txt"),
       "a TEXT file that is not UTF-8");
  PASS(Read("caf\xe9\nx\n", nil, @"/a/x.txt") == 0,
       "a Latin-1 file with LF is left to the usual guess");

  PASS(Read("Gr\xfc\xdf" "e\r", nil, @"/a/x.txt") == NSISOLatin1StringEncoding,
       "Latin-1 with CR");
  PASS(Read("\xfc" "ber\r", nil, @"/a/x.txt") == NSISOLatin1StringEncoding,
       "Latin-1 letter at the start of a word");
  PASS(IsMac("Gr\xfc\r", "TEXTttxt", @"/a/x.txt"), "the Mac type comes first");
  PASS(IsMac("It\xd5s \xd2" "fine\xd3 \xd1 ok\xc9\r", nil, @"/a/x.txt"),
       "curly quotes and dashes are Mac text");
  PASS(IsMac("caf\x8e \xd2" "bar\xd3 \xfa\r", nil, @"/a/x.txt"),
       "an accent below 0xA0 is Mac text");
  PASS(IsMac("Stra\xa7" "e\r", nil, @"/a/x.txt"), "so is a Mac sharp s");
  PASS_EQUAL(Again("Gr\xfc\xdf" "e\r", NSISOLatin1StringEncoding),
             Bytes("Gr\xfc\xdf" "e\r"), "Latin-1 and CR come back");

  [pool release];
  return 0;
}
