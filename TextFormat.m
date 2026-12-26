/*
 * Copyright (c) 2026 Simon Peter
 *
 * SPDX-License-Identifier: BSD-2-Clause
 */

#import "TextFormat.h"

#ifdef __linux__
#include <sys/xattr.h>
#endif

static const char FinderInfoAttribute[] = "user.com.apple.FinderInfo";

NSString *TextWithLFLineEndings(NSString *text, TextLineEnding *ending)
{
  NSUInteger length = [text length], i, lf = 0, cr = 0, crlf = 0;

  *ending = TextLineEndingLF;
  for (i = 0; i < length; i++)
    {
      unichar c = [text characterAtIndex: i];

      if (c == '\r' && i + 1 < length && [text characterAtIndex: i + 1] == '\n')
        {
          crlf++;
          i++;
        }
      else if (c == '\r')
        {
          cr++;
        }
      else if (c == '\n')
        {
          lf++;
        }
    }
  if (cr > 0 && lf == 0 && crlf == 0)
    {
      *ending = TextLineEndingCR;
      return [text stringByReplacingOccurrencesOfString: @"\r"
                                             withString: @"\n"];
    }
  if (crlf > 0 && lf == 0 && cr == 0)
    {
      *ending = TextLineEndingCRLF;
      return [text stringByReplacingOccurrencesOfString: @"\r\n"
                                             withString: @"\n"];
    }
  return text;
}

NSString *TextWithLineEndings(NSString *text, TextLineEnding ending)
{
  if (ending == TextLineEndingLF)
    {
      return text;
    }
  return [text stringByReplacingOccurrencesOfString: @"\n"
           withString: ending == TextLineEndingCR ? @"\r" : @"\r\n"];
}

static BOOL IsASCIILetter(unsigned char c)
{
  return (c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z');
}

/* Whether the bytes read as Latin-1 rather than Mac OS Roman.  Mac OS Roman
   has its accented letters in 0x80-0x9F, where Latin-1 has only controls.
   From 0xC0 up it has the quotes and dashes of ordinary Mac text, so a byte
   there is not enough: it has to be a small letter of Latin-1 inside a word. */
static BOOL LooksLatin1(const unsigned char *bytes, NSUInteger length)
{
  BOOL letter = NO;
  NSUInteger i;

  for (i = 0; i < length; i++)
    {
      unsigned char c = bytes[i];

      if (c >= 0x80 && c <= 0x9F)
        return NO;
      if (c >= 0xDF && c != 0xF7
          && ((i > 0 && IsASCIILetter(bytes[i - 1]))
              || (i + 1 < length && IsASCIILetter(bytes[i + 1]))))
        letter = YES;
    }
  return letter;
}

NSStringEncoding TextFileClassicEncoding(NSData *data, NSData *finderInfo,
                                         NSString *path)
{
  const unsigned char *bytes = [data bytes];
  NSUInteger length = [data length], i;
  BOOL high = NO, lf = NO, cr = NO, utf8;
  BOOL typedText = [finderInfo length] >= 4
    && memcmp([finderInfo bytes], "TEXT", 4) == 0;
  NSString *decoded;

  for (i = 0; i < length; i++)
    {
      high |= bytes[i] >= 0x80;
      lf |= bytes[i] == '\n';
      cr |= bytes[i] == '\r';
    }
  decoded = [[NSString alloc] initWithData: data encoding: NSUTF8StringEncoding];
  utf8 = decoded != nil;
  [decoded release];

  /* Text of other scripts is rarely valid UTF-8 by chance. */
  if (utf8 && high)
    return 0;
  if (lf)
    return (typedText && !utf8) ? NSMacOSRomanStringEncoding : 0;
  if (cr)
    return (!typedText && LooksLatin1(bytes, length))
             ? NSISOLatin1StringEncoding : NSMacOSRomanStringEncoding;
  /* One line: the type tells, and for plain ASCII only when nothing in the
     name says it is a host file. */
  return (typedText && (!utf8 || [[path pathExtension] length] == 0))
           ? NSMacOSRomanStringEncoding : 0;
}

NSData *TextFinderInfo(NSString *path)
{
  NSString *helper = [[[path stringByDeletingLastPathComponent]
    stringByAppendingPathComponent: @".finf"]
    stringByAppendingPathComponent: [path lastPathComponent]];
  NSData *data = [NSData dataWithContentsOfFile: helper];

  if ([data length] >= 16)
    return data;
#ifdef __linux__
  {
    char info[32];
    ssize_t size = getxattr([path fileSystemRepresentation],
                            FinderInfoAttribute, info, sizeof(info));

    if (size >= 16)
      return [NSData dataWithBytes: info length: size];
  }
#endif
  return nil;
}

void SetTextFinderInfo(NSData *info, NSString *path)
{
#ifdef __linux__
  if (info != nil)
    setxattr([path fileSystemRepresentation], FinderInfoAttribute,
             [info bytes], [info length], 0);
#endif
}
