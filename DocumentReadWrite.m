/*
  DocumentReadWrite.m
  Copyright (c) 1995-1996, NeXT Software, Inc.
  All rights reserved.
  Author: Ali Ozer

  You may freely copy, distribute and reuse the code in this example.
  NeXT disclaims any warranty of any kind, expressed or implied,
  as to its fitness for any particular use.

  File I/O code... We define a few convenience methods on NSAttributedString as well.
*/

#import <AppKit/AppKit.h>
#import "Document.h"
#import "Preferences.h"
#import <sys/stat.h>


#import <string.h>		// For memcmp()...

static const unsigned char	bigMarker[]		= {0xff, 0xfe};
static const unsigned char	littleMarker[]	= {0xfe, 0xff};
static const unsigned char	utf8Marker[]	= {0xef, 0xbb, 0xbf};
static const unsigned char	rtfHeader[]		= {'{', '\\', 'r', 't', 'f'};

@interface NSAttributedString (EditExtensions)

- (id) initWithRTF:(NSData *)data
          viewSize:(NSSize *)size
 hyphenationFactor:(float *)factor
documentAttributes:(NSDictionary **)docAttrs;

- (id) initWithRTFDFile: (NSString *)path
               viewSize:(NSSize *)size
      hyphenationFactor:(float *)factor
     documentAttributes:(NSDictionary **)docAttrs;

- (BOOL) writeRTFDToFile: (NSString *)path
         updateFilenames: (BOOL)flag
                viewSize: (NSSize)size
       hyphenationFactor: (float)factor
      documentAttributes: (NSDictionary *)docAttrs;

- (NSData *) RTFFromRange: (NSRange)range
                 viewSize: (NSSize)size
        hyphenationFactor: (float)factor
       documentAttributes: (NSDictionary *)docAttrs;

@end
			
@implementation NSAttributedString (EditExtensions)
static float
defaultPadding (void)
{
  static float	padding = -1;

  if (padding < 0.0) {
    NSTextContainer	*container = [[NSTextContainer alloc] init];

    padding = [container lineFragmentPadding];
    [container release];
  }
  return padding;
}

- (id) initWithRTF:(NSData *)data
          viewSize:(NSSize *)size 
 hyphenationFactor:(float *)factor
documentAttributes:(NSDictionary **)docAttrs
{
  if ((self = [self initWithRTF: data documentAttributes: docAttrs])) {
    NSValue		*value;
    NSNumber	*number;

    if (size && (value = [*docAttrs objectForKey: @"PaperSize"])) {
      *size = [value sizeValue];

      /* The size has the 12 pt padding from old Edit; compensate for that... Note that we should really be getting the margins here! */
      if (size->width > 0 && size->height > 0)
        size->width = size->width - (6.0 * 2) + (defaultPadding () * 2);
    }

    if (factor && (number = [*docAttrs objectForKey: @"HyphenationFactor"]))
      *factor = [number floatValue];
  }
  return self; 
}

- (id) initWithRTFDFile:(NSString *)path 
               viewSize:(NSSize *)size
      hyphenationFactor:(float *)factor
     documentAttributes:(NSDictionary **)docAttrs
{
  if ((self = [self initWithPath: path documentAttributes: docAttrs])) {
    NSValue		*value;
    NSNumber	*number;

    if (size && (value = [*docAttrs objectForKey: @"PaperSize"])) {
      *size = [value sizeValue];

      // The size has the 12 pt padding from old Edit; compensate for that...
      // Note that we should really be getting the margins here!
      if (size->width > 0 && size->height > 0)
        size->width = size->width - (6.0 * 2) + (defaultPadding () * 2);
    }

    if (factor && (number = [*docAttrs objectForKey:@"HyphenationFactor"]))
      *factor = [number floatValue];
  }
  return self;
}

- (BOOL) writeRTFDToFile:(NSString *)path
         updateFilenames:(BOOL)flag
                viewSize:(NSSize)size
       hyphenationFactor:(float)factor
      documentAttributes:(NSDictionary *)docAttrs
{
  NSMutableDictionary	*dict = [NSMutableDictionary dictionaryWithDictionary: docAttrs];

  [dict setObject: [NSValue valueWithSize: NSMakeSize (size.width + (6.0 * 2) - (defaultPadding () * 2), size.height)] forKey: @"PaperSize"];
  [dict setObject: [NSNumber numberWithFloat: factor] forKey: @"HyphenationFactor"];
  NSFileWrapper	*wrapper = [self RTFDFileWrapperFromRange: NSMakeRange (0, [self length]) documentAttributes: dict];

  if (wrapper) {
    return [wrapper writeToFile: path atomically: YES updateFilenames: flag];
  } else {
    return NO;
  }
}

- (NSData *) RTFFromRange:(NSRange)range
                 viewSize:(NSSize)size
        hyphenationFactor:(float)factor
       documentAttributes:(NSDictionary *)docAttrs
{
  NSMutableDictionary	*dict = [NSMutableDictionary dictionaryWithDictionary: docAttrs];

  [dict setObject: [NSValue valueWithSize: NSMakeSize (size.width + (6.0 * 2) - (defaultPadding () * 2), size.height)] forKey: @"PaperSize"];
  [dict setObject: [NSNumber numberWithFloat: factor] forKey: @"HyphenationFactor"];

  return [self RTFFromRange: range documentAttributes: dict];
}

@end


@interface Document (ReadWritePrivate)
- (BOOL) _loadFromPath:(NSString *)fileName
              encoding:(int)encoding
   undecodableEncoding:(int *)undecodableEncoding;
- (void) _takeDocumentAttributes:(NSDictionary *)docAttrs;
- (NSDictionary *) _documentAttributesForSaving;
@end

@implementation Document (ReadWrite)

/* The settings a rich text file holds besides its text and layout. */
- (void) _takeDocumentAttributes:(NSDictionary *)docAttrs
{
  [self setReadOnly:[[docAttrs objectForKey:NSReadOnlyDocumentAttribute] intValue] > 0];
  [documentInfo removeAllObjects];
  for (NSString *key in DocumentInfoKeys()) {
    id value = [docAttrs objectForKey:key];

    if (value != nil) {
      [documentInfo setObject:value forKey:key];
    }
  }
}

- (NSDictionary *) _documentAttributesForSaving
{
  NSMutableDictionary *docAttrs = [NSMutableDictionary dictionaryWithDictionary:documentInfo];

  if (isReadOnly) {
    [docAttrs setObject:[NSNumber numberWithInt:1] forKey:NSReadOnlyDocumentAttribute];
  }
  return docAttrs;
}

NSString * const DocumentErrorDomain = @"io.github.gershwin-desktop.TextEdit";

/* The alert for a file that cannot be opened says why: either the text
 * is not valid in the encoding it was read in, or the file is not one
 * TextEdit reads. */
static NSError *OpenError(NSString *fileName, int undecodableEncoding)
{
  NSString *name = [fileName lastPathComponent];
  NSString *description;
  NSString *suggestion;
  NSInteger code;

  if (undecodableEncoding != UnknownStringEncoding) {
    code = DocumentWrongEncodingError;
    description = [NSString stringWithFormat:
                     _(@"The document \"%@\" could not be opened as %@."),
                   name,
                   [NSString localizedNameOfStringEncoding:undecodableEncoding]];
    suggestion = _(@"Choose another text encoding in the Open panel.");
  } else {
    code = DocumentUnreadableError;
    description = [NSString stringWithFormat:
                     _(@"The document \"%@\" could not be opened."), name];
    suggestion = _(@"The file could not be read, or it is not a text document.");
  }
  return [NSError errorWithDomain:DocumentErrorDomain
                             code:code
                         userInfo:[NSDictionary dictionaryWithObjectsAndKeys:
                                     description, NSLocalizedDescriptionKey,
                                     suggestion, NSLocalizedRecoverySuggestionErrorKey,
                                     nil]];
}

- (BOOL) loadFromPath:(NSString *)fileName
             encoding:(int)encoding
                error:(NSError **)error
{
  int undecodableEncoding = UnknownStringEncoding;

  if ([self _loadFromPath:fileName
                 encoding:encoding
      undecodableEncoding:&undecodableEncoding]) {
    return YES;
  }
  if (error != NULL) {
    *error = OpenError(fileName, undecodableEncoding);
  }
  return NO;
}

/*
  Loads from the specified path, sets encoding and textStorage. Note that if
  the file looks like RTF or RTFD, this method will open the file in rich
  text mode, regardless of the setting of encoding. Plain text that is not
  valid in the encoding fails and names it in undecodableEncoding. Only
  when the encoding was left to TextEdit, and the file is not UTF-8, is the
  legacy code page of the user's language tried as well.
*/
- (BOOL) _loadFromPath:(NSString *)fileName
              encoding:(int)encoding
   undecodableEncoding:(int *)undecodableEncoding
{
  NSData        *fileContentsAsData = nil;
  NSDictionary	*attrs;
  NSString      *extension = [fileName pathExtension];
  BOOL          success = NO;
  BOOL          isDirectory;
  BOOL          automatic = NO;
  BOOL          ignoreRichText = [[Preferences objectForKey:IgnoreRichText] boolValue];
	
  if (!(attrs = [[NSFileManager defaultManager] fileAttributesAtPath: fileName traverseLink: YES]))
    return NO;

  isDirectory = [[attrs fileType] isEqualToString: NSFileTypeDirectory];

  if (isDirectory)
    {
      if (![@"rtfd" isEqual:extension])	// if directory, should be .rtfd
        return NO;
      encoding = RichTextWithGraphicsStringEncoding;
    }
  else if ([@"rtf" isEqual: extension] && !ignoreRichText)
    { // file looks like RTF
      encoding = RichTextStringEncoding;
    }
  else if (encoding == UnknownStringEncoding)
    { // do some autodetection
      if ((fileContentsAsData = [[NSData alloc] initWithContentsOfFile: fileName]))
        {
          const unsigned char *bytes = [fileContentsAsData bytes];
          unsigned            len = [fileContentsAsData length];

          //  Unicode plain text files start with the Unicode BOM char;
          //  check for that first...
          if (((len & 1) == 0) && (len >= 2)
              && (!memcmp (bytes, bigMarker, 2)
                  || !memcmp (bytes, littleMarker, 2)))
            {
              encoding = NSUnicodeStringEncoding;
            }
          else if ((len > 2) && (!memcmp(bytes, utf8Marker, 3)))
            {
              encoding = NSUTF8StringEncoding;
            }
          else if (((len >= 6) && !memcmp(bytes, rtfHeader, 5)) && !ignoreRichText)
            {
              encoding = RichTextStringEncoding;
            }

          if (encoding == UnknownStringEncoding)
            {
              automatic = ([[Preferences objectForKey:PlainTextEncodingForOpening] intValue]
                           == UnknownStringEncoding);
              encoding = [Preferences plainTextEncodingForOpening];
              /* A text of a classic Macintosh program stays one. */
              if (automatic)
                {
                  NSStringEncoding classic
                    = TextFileClassicEncoding(fileContentsAsData,
                                              TextFinderInfo(fileName),
                                              fileName);

                  if (classic != 0)
                    {
                      encoding = classic;
                      automatic = NO;
                    }
                }
            }
        }
      else
        {
          return NO;	/* File couldn't be opened, I guess */
        }
    }

  if (encoding == RichTextWithGraphicsStringEncoding)
    {
      NSSize         size = NSZeroSize;
      float          factor = 0.0;
      NSDictionary   *docAttrs = nil;
      NSTextStorage  *newTextStorage = [[NSTextStorage alloc] initWithRTFDFile:fileName
                                                                      viewSize:&size
                                                             hyphenationFactor:&factor
                                                            documentAttributes:&docAttrs];

      if (newTextStorage)
        {
          [self setRichText:YES];
        
          if (size.width > 0 && size.height > 0 && ![self hasMultiplePages])
            [self setViewSize: size];

          [self setHyphenationFactor: factor];
          [[self layoutManager] replaceTextStorage: newTextStorage];
          [textStorage release];
          textStorage = newTextStorage;
          [self _takeDocumentAttributes: docAttrs];
          success = YES;
          documentEncoding = encoding;
        }
    }
  else
    {
      if (!fileContentsAsData)
        fileContentsAsData = [[NSData alloc] initWithContentsOfFile:fileName];
      
      if (fileContentsAsData)
        {
          if (encoding == RichTextStringEncoding)
            {
              NSSize        size = NSZeroSize;
              float         factor = 0.0;
              NSDictionary  *docAttrs = nil;
              NSTextStorage *newTextStorage = [[NSTextStorage alloc] initWithRTF:fileContentsAsData
                                                                        viewSize:&size
                                                               hyphenationFactor:&factor
                                                              documentAttributes:&docAttrs];

              if (newTextStorage)
                {
                  [self setRichText:YES];

                  if (size.width > 0 && size.height > 0 && ![self hasMultiplePages])
                    [self setViewSize:size];

                  [self setHyphenationFactor:factor];
                  [[self layoutManager] replaceTextStorage:newTextStorage];
                  [textStorage release];
                  textStorage = newTextStorage;
                  [self _takeDocumentAttributes:docAttrs];
                  documentEncoding = encoding;
                  success = YES;
                }
            }
          else
            {
              NSString *fileContents = [[NSString alloc] initWithData:fileContentsAsData 
                                                             encoding:encoding];

              if (!fileContents && automatic)
                {
                  int legacy = [Preferences legacyPlainTextEncoding];

                  if (legacy != UnknownStringEncoding && legacy != encoding)
                    {
                      fileContents = [[NSString alloc] initWithData:fileContentsAsData
                                                           encoding:legacy];
                      if (fileContents)
                        {
                          encoding = legacy;
                        }
                    }
                }
              if (!fileContents)
                {
                  *undecodableEncoding = encoding;
                }

              if (fileContents)
                {
                  NSString *lfContents
                    = TextWithLFLineEndings(fileContents, &lineEnding);

                  /* The text is put in a storage no layout manager watches
                     yet: an edit of the whole document in the shown one
                     would move the insertion point to its end, which lays
                     out and scrolls to all of it. */
                  NSTextStorage *newTextStorage = [[NSTextStorage alloc] init];
                  NSNotificationCenter *center = [NSNotificationCenter defaultCenter];

                  /* Tab stops are set while the edit is processed. */
                  [center addObserver:self
                             selector:@selector(textStorageDidProcessEditing:)
                                 name:NSTextStorageDidProcessEditingNotification
                               object:newTextStorage];
                  [newTextStorage beginEditing];
                  [newTextStorage replaceCharactersInRange:NSMakeRange(0, 0)
                                                withString:lfContents];
                  [newTextStorage setAttributes:[self _textAttributesForRichText:NO]
                                          range:NSMakeRange(0, [newTextStorage length])];
                  [newTextStorage endEditing];
                  [center removeObserver:self
                                    name:NSTextStorageDidProcessEditingNotification
                                  object:newTextStorage];

                  [center removeObserver:self
                                    name:NSTextStorageDidProcessEditingNotification
                                  object:textStorage];
                  [[self layoutManager] replaceTextStorage:newTextStorage];
                  [textStorage release];
                  textStorage = newTextStorage;
                  [self _setUpForRichText:NO];
                  [fileContents release];
                  encodingIfPlainText = encoding;
                  documentEncoding = encoding;
                  success = YES;
                }
            }
        }
    }
  [fileContentsAsData release];

  /* Applying the plain or rich text attributes goes through the text
   * view like an edit, which marks the document edited and records an
   * undo step; the text just read is the saved state, so neither holds. */
  if (success) {
    [self setDocumentEdited:NO];
    [undoManager removeAllActions];
  }
  return success;
}

- (BOOL) saveToPath: (NSString *)fileName encoding: (int)encoding updateFilenames: (BOOL)updateFileNamesFlag
{
  NSFileManager *fileManager = [NSFileManager defaultManager];
  /* Read before the file is moved aside; writing replaces it. */
  NSData        *finderInfo = TextFinderInfo([fileName stringByResolvingSymlinksInPath]);
  /* The file's line ends, unless the text now goes into another encoding. */
  TextLineEnding ending = (lineEnding == TextLineEndingCR
                           && encoding != documentEncoding)
                            ? TextLineEndingLF : lineEnding;
  NSDictionary  *curAttributes = [fileManager fileAttributesAtPath: fileName traverseLink: YES];
  NSString      *actualFileNameToSave = [fileName stringByResolvingSymlinksInPath];	// follow links to save
  BOOL          success = NO;

  /* The name~ file is only touched when backups are kept: otherwise it
   * may well belong to another editor, and deleting it is not ours to do. */
  if (curAttributes && ![[Preferences objectForKey: DeleteBackup] boolValue]) {
    NSString	*backupFileName = [actualFileNameToSave stringByAppendingString: @"~"];

    if ([fileManager fileExistsAtPath: backupFileName]) {
      [fileManager removeFileAtPath: backupFileName handler: nil];
    }
    [fileManager movePath: actualFileNameToSave toPath: backupFileName handler: nil];
  }

  switch (encoding) {
  case RichTextWithGraphicsStringEncoding:
    success = [textStorage writeRTFDToFile: actualFileNameToSave updateFilenames: updateFileNamesFlag viewSize: [self viewSize] hyphenationFactor: [self hyphenationFactor] documentAttributes: [self _documentAttributesForSaving]];
    break;

  case RichTextStringEncoding: {
    NSData *data = [textStorage RTFFromRange: NSMakeRange (0, [textStorage length]) viewSize: [self viewSize] hyphenationFactor: [self hyphenationFactor] documentAttributes: [self _documentAttributesForSaving]];
    success = data && [data writeToFile: actualFileNameToSave atomically: YES];
    break;
  }

  case NSUTF8StringEncoding: {
    NSData        *bom = [NSData dataWithBytes: &utf8Marker length: sizeof (utf8Marker)];
    NSMutableData *buff = [[[NSMutableData alloc] init] autorelease];
    NSData        *data = [TextWithLineEndings([textStorage string], ending) dataUsingEncoding: encoding];

    if (!data)
      break;

    if ([[Preferences objectForKey: AppendBOM] boolValue]) {
      [buff appendData: bom];
    }

    [buff appendData: data];
    success = [buff writeToFile: actualFileNameToSave atomically: YES];
    break;
  }

  default: {
    NSData *data = [TextWithLineEndings([textStorage string], ending) dataUsingEncoding: encoding];

    success = data && [data writeToFile: actualFileNameToSave atomically: YES];
    break;
  }
  }

  if (success && encoding != RichTextStringEncoding
      && encoding != RichTextWithGraphicsStringEncoding) {
    lineEnding = ending;
    documentEncoding = encoding;
  }
  if (success) {
    /* A new Mac OS Roman text gets the type its programs look for. */
    if (finderInfo == nil && encoding == NSMacOSRomanStringEncoding
        && ending == TextLineEndingCR) {
      static const char plain[32] = "TEXTttxt\001";

      finderInfo = [NSData dataWithBytes: plain length: sizeof (plain)];
    }
    SetTextFinderInfo(finderInfo, actualFileNameToSave);
  }

  /*
    Apply the original permissions to the new file. Also make it writable
    if needed.
  */
  if (success && curAttributes) {
    id	permissions = [curAttributes objectForKey: NSFilePosixPermissions];

    if (permissions) {
      if ([[Preferences objectForKey: SaveFilesWritable] boolValue]) {
        permissions = [NSNumber numberWithUnsignedLong: ([permissions unsignedLongValue] | 0200)];
      }

      [fileManager changeFileAttributes: [NSDictionary dictionaryWithObjectsAndKeys: permissions, NSFilePosixPermissions, nil] atPath: actualFileNameToSave];
    }
  }
  return success;
}

@end


/*
  2/21/95 aozer	Created for Edit II.
  4/11/95 aozer	Added some preliminary paper size support
  4/13/95 aozer	Permissions
  7/21/95 aozer	Follow links correctly for saving
  11/7/96 aozer	Read/write hyphenation factor in RTF files
*/
