/*
 * Copyright (c) 2026 Simon Peter
 *
 * SPDX-License-Identifier: BSD-2-Clause
 */

/*
 * How a plain text file writes its text besides the encoding: its line ends
 * and the type the file system keeps with it.  A file is saved the way it was
 * found, so that nothing changes that the user did not change.
 */

#import <Foundation/Foundation.h>

typedef enum {
  TextLineEndingLF = 0,
  TextLineEndingCR,
  TextLineEndingCRLF
} TextLineEnding;

/* text with LF line ends and, in ending, what it had; text whose lines do not
   all end alike is returned as it is, with TextLineEndingLF. */
NSString *TextWithLFLineEndings(NSString *text, TextLineEnding *ending);
NSString *TextWithLineEndings(NSString *text, TextLineEnding ending);

/* The encoding of a file that looks like one of a classic Macintosh program:
   it ends its lines with CR or says that it is a TEXT file, and is not UTF-8
   text.  That is Mac OS Roman, or ISO Latin-1 for an untyped file with CR
   line ends whose bytes say so.  0 for any other file. */
NSStringEncoding TextFileClassicEncoding(NSData *data, NSData *finderInfo,
                                         NSString *path);

/* The 32 bytes of Finder information of the file at path, nil if none. */
NSData *TextFinderInfo(NSString *path);
void SetTextFinderInfo(NSData *info, NSString *path);
