#import <Foundation/NSObject.h>
#import <Foundation/NSDictionary.h>
#import <AppKit/NSFont.h>
#import "Document.h"

/* Keys in the dictionary... */   
#define RichTextFont @"RichTextFont"
#define PlainTextFont @"PlainTextFont"
#define DeleteBackup @"DeleteBackup"
#define AppendBOM @"AppendBOM"
#define SaveFilesWritable @"SaveFilesWritable"
/* YES when new documents are rich text; plain text is the default. The
 * old RichText key held the opposite of its name and is not read. */
#define RichText @"RichTextForNewDocuments"
#define ShowPageBreaks @"ShowPageBreaks"
#define WindowWidth @"WidthInChars"
#define WindowHeight @"HeightInChars"
#define PlainTextEncoding @"PlainTextEncoding"
#define TabWidth @"TabWidth"
#define ForegroundLayoutToIndex @"ForegroundLayoutToIndex"
#define OpenPanelFollowsMainWindow @"OpenPanelFollowsMainWindow"

@interface Preferences: NSObject
{
  // Save Options
  id	deleteBackupMatrix;
  id	saveFilesWritableButton;
  id	appendBOMButton;
  // New Document Format
  id	richTextMatrix;
  // Fonts
  id	richTextFontNameField;
  id	plainTextFontNameField;
  // Window Size
  id	windowWidthField;
  id	windowHeightField;
  // Plain TextEncoding
  id	plainTextEncodingPopup;

  NSMutableDictionary	*values;
}

/* Convenience for getting global preferences */
+ (id)objectForKey:(id)key;
/*
  The encoding plain text is read and written in when no other is asked
  for: the one chosen in Preferences, or UTF-8 while that is Default.
*/
+ (int)plainTextEncoding;

+ (Preferences *)sharedInstance;

/* The current preferences; contains values for the documented keys */
- (NSDictionary *)preferences;

/* Shows the panel */
- (void)showPanel:(id)sender;

/* Action of the controls in the panel; the change is saved at once */
- (void)miscChanged:(id)sender;
/* Request to change the rich text font */
- (void)changeRichTextFont:(id)sender;
/* Request to change the plain text font */
- (void)changePlainTextFont:(id)sender;
/* Sent by the font manager */
- (void)changeFont:(id)fontManager;

@end
