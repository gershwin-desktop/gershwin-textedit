/*
  Preferences.m
  Copyright (c) 1995-1996, NeXT Software, Inc.
  All rights reserved.
  Author: Ali Ozer

  You may freely copy, distribute and reuse the code in this example.
  NeXT disclaims any warranty of any kind, expressed or implied,
  as to its fitness for any particular use.
*/

#import "Preferences.h"
#import "Localization.h"
#import <Foundation/Foundation.h>
#import <AppKit/AppKit.h>

static NSDictionary *defaultValues (void)
{
  static NSDictionary *dict = nil;
  if (!dict) {
    dict = [[NSDictionary alloc] initWithObjectsAndKeys:
                               [NSNumber numberWithBool:YES], DeleteBackup, 
                               [NSNumber numberWithBool:NO], AppendBOM, 
                               [NSNumber numberWithBool:NO], SaveFilesWritable, 
                               [NSNumber numberWithBool:NO], RichText, 
                               [NSNumber numberWithBool:NO], ShowPageBreaks,
                               [NSNumber numberWithBool:NO], OpenPanelFollowsMainWindow,
                               [NSNumber numberWithInt:80], WindowWidth, 
                               [NSNumber numberWithInt:30], WindowHeight, 
                               [NSNumber numberWithInt:UnknownStringEncoding], PlainTextEncoding,
                               [NSNumber numberWithInt:8], TabWidth,
                               [NSNumber numberWithInt:100000], ForegroundLayoutToIndex,		
                               [NSFont userFixedPitchFontOfSize:0.0], PlainTextFont, 
                               [NSFont userFontOfSize:0.0], RichTextFont, 
                               nil];
  }
  return dict;
}

@interface Preferences ()
- (void)_save;
- (void)updateUI;
- (void)_removeButtonRow;
- (void)_fitTranslatedText;
- (BOOL)_storeSizeFromField:(NSTextField *)field forKey:(NSString *)key;
+ (NSMutableDictionary *)_preferencesFromDefaults;
@end

@implementation Preferences

static Preferences *sharedInstance = nil;

/* Window sizes outside this range would make windows unusable. */
#define MinimumWindowSize 1
#define MaximumWindowSize 10000

/* Margins around the boxes of the panel, from the Gershwin appearance
 * metrics; the interface file has NeXT ones. */
#define ContentTopMargin 15.0
#define ContentSideMargin 24.0
#define ContentBottomMargin 20.0

+ (id)objectForKey:(id)key
{
  return [[[self sharedInstance] preferences] objectForKey:key];
}

+ (int)plainTextEncoding
{
  int encoding = [[self objectForKey:PlainTextEncoding] intValue];

  if (encoding == UnknownStringEncoding) {
    return NSUTF8StringEncoding;
  }
  return encoding;
}

+ (Preferences *)sharedInstance
{
  if (sharedInstance == nil) {
    sharedInstance = [[self alloc] init];
  }
  return sharedInstance;
}

- (id)init
{
  if ((self = [super init]) != nil) {
    values = [[[self class] _preferencesFromDefaults] retain];
  }
  return self;
}

- (void)dealloc
{
  [values release];
  [super dealloc];
}

- (NSDictionary *)preferences
{
  return values;
}

- (void)showPanel:(id)sender
{
  if (!richTextFontNameField) {
    if (![NSBundle loadNibNamed:@"Preferences" owner:self]) {
      [NSException raise:NSInternalInconsistencyException
                  format:@"Preferences.gorm could not be loaded"];
    }
    LocalizeWindow([richTextFontNameField window]);
    [self _fitTranslatedText];
    [self _removeButtonRow];
    [[richTextFontNameField window] setExcludedFromWindowsMenu:YES];
    [[richTextFontNameField window] setMenu:nil];
    [self updateUI];
    [[richTextFontNameField window] center];
  }
  [[richTextFontNameField window] makeKeyAndOrderFront:nil];
}

- (void)awakeFromNib
{
  [deleteBackupMatrix setRefusesFirstResponder:YES];
  [saveFilesWritableButton setRefusesFirstResponder:YES];
  [richTextMatrix setRefusesFirstResponder:YES];
  [richTextFontNameField setRefusesFirstResponder:YES];
  [plainTextFontNameField setRefusesFirstResponder:YES];
  [plainTextEncodingPopup setRefusesFirstResponder:YES];
  /* The size fields report every keystroke, so a size takes effect
   * without pressing Return. */
  [windowWidthField setDelegate:self];
  [windowHeightField setDelegate:self];
}

/* Changes take effect as they are made, so the Revert, Set Default and
 * Ok buttons of the panel have nothing left to do. The boxes that remain
 * get the standard margins. */
- (void)_removeButtonRow
{
  NSWindow *window = [richTextFontNameField window];
  NSView *content = [window contentView];
  NSArray *subviews = [[[content subviews] copy] autorelease];
  NSRect used = NSZeroRect;
  NSEnumerator *e;
  NSView *view;
  NSPoint offset;

  e = [subviews objectEnumerator];
  while ((view = [e nextObject]) != nil) {
    if ([view isKindOfClass:[NSButton class]]
        && [(NSButton *)view target] == self
        && (sel_isEqual([(NSButton *)view action], @selector(revert:))
            || sel_isEqual([(NSButton *)view action], @selector(makeDefault:))
            || sel_isEqual([(NSButton *)view action], @selector(ok:)))) {
      [view removeFromSuperview];
    } else {
      used = NSIsEmptyRect(used) ? [view frame] : NSUnionRect(used, [view frame]);
    }
  }
  if ([[content subviews] count] != [subviews count] - 3) {
    [NSException raise:NSInternalInconsistencyException
                format:@"Preferences.gorm no longer has the three buttons"];
  }

  offset = NSMakePoint(ContentSideMargin - NSMinX(used),
                       ContentBottomMargin - NSMinY(used));
  e = [[content subviews] objectEnumerator];
  while ((view = [e nextObject]) != nil) {
    [view setFrameOrigin:NSMakePoint(NSMinX([view frame]) + offset.x,
                                     NSMinY([view frame]) + offset.y)];
  }
  [window setContentSize:NSMakeSize(NSWidth(used) + 2 * ContentSideMargin,
                                    NSHeight(used) + ContentTopMargin
                                    + ContentBottomMargin)];
}

/* The interface file sizes the panel for English; translations are often
 * longer. All boxes keep one width so their edges line up. */
- (void)_fitTranslatedText
{
  NSView *content = [[richTextFontNameField window] contentView];
  NSArray *keep = [NSArray arrayWithObjects:richTextFontNameField,
                           plainTextFontNameField, nil];
  CGFloat growth = 0;

  for (NSView *view in [content subviews]) {
    if ([view isKindOfClass:[NSBox class]]) {
      /* Not inside MAX(), which would lay the box out twice. */
      CGFloat boxGrowth = FitContentsToText([[(NSBox *)view contentView] subviews], keep);

      growth = MAX(growth, boxGrowth);
    }
  }
  for (NSView *view in [content subviews]) {
    if ([view isKindOfClass:[NSBox class]]) {
      NSRect frame = [view frame];

      frame.size.width += growth;
      [view setFrame:frame];
      [view setNeedsDisplay:YES];
    }
  }
  /* The pop-up spans its box, so it widens with it. */
  NSRect popupFrame = [plainTextEncodingPopup frame];

  popupFrame.size.width += growth;
  [plainTextEncodingPopup setFrame:popupFrame];
}

static void showFontInField(NSFont *font, NSTextField *field)
{
  NSString *fontName = @"";

  if (font) {
    fontName = [NSString stringWithFormat:@"%@ %g",
                         [font fontName], [font pointSize]];
  }

  [field setStringValue:fontName];
}

- (void)updateUI
{
  showFontInField([values objectForKey:RichTextFont], richTextFontNameField);
  showFontInField([values objectForKey:PlainTextFont], plainTextFontNameField);
  [deleteBackupMatrix selectCellWithTag:[[values objectForKey:DeleteBackup] boolValue] ? 1 : 0];
  [saveFilesWritableButton setState:[[values objectForKey:SaveFilesWritable] boolValue]];
  [appendBOMButton setState:[[values objectForKey:AppendBOM] boolValue]];
  /* The matrix tags its Rich text cell 0 and its Plain text cell 1. */
  [richTextMatrix selectCellWithTag:[[values objectForKey:RichText] boolValue] ? 0 : 1];
  [windowWidthField setIntValue:[[values objectForKey:WindowWidth] intValue]];
  [windowHeightField setIntValue:[[values objectForKey:WindowHeight] intValue]];
  SetUpEncodingPopupButton(plainTextEncodingPopup, [[values objectForKey:PlainTextEncoding] intValue], YES);
}

/* Returns NO, and keeps the stored size, while the field holds no
 * usable size, which happens in the middle of typing a new one. */
- (BOOL)_storeSizeFromField:(NSTextField *)field forKey:(NSString *)key
{
  NSScanner *scanner = [NSScanner scannerWithString:[field stringValue]];
  int size;

  if (![scanner scanInt:&size] || ![scanner isAtEnd]
      || size < MinimumWindowSize || size > MaximumWindowSize) {
    return NO;
  }
  [values setObject:[NSNumber numberWithInt:size] forKey:key];
  return YES;
}

- (void)miscChanged:(id)sender
{
  [values setObject:[NSNumber numberWithBool:[[deleteBackupMatrix selectedCell] tag] != 0]
             forKey:DeleteBackup];
  [values setObject:[NSNumber numberWithBool:[[richTextMatrix selectedCell] tag] == 0]
             forKey:RichText];
  [values setObject:[NSNumber numberWithBool:[saveFilesWritableButton state] == NSOnState]
             forKey:SaveFilesWritable];
  [values setObject:[NSNumber numberWithBool:[appendBOMButton state] == NSOnState]
             forKey:AppendBOM];
  [values setObject:[NSNumber numberWithInt:[[plainTextEncodingPopup selectedItem] tag]]
             forKey:PlainTextEncoding];

  /* A field left with an unusable size shows the size in effect again. */
  if (![self _storeSizeFromField:windowWidthField forKey:WindowWidth]) {
    [windowWidthField setIntValue:[[values objectForKey:WindowWidth] intValue]];
  }
  if (![self _storeSizeFromField:windowHeightField forKey:WindowHeight]) {
    [windowHeightField setIntValue:[[values objectForKey:WindowHeight] intValue]];
  }
  [self _save];
}

- (void)controlTextDidChange:(NSNotification *)notification
{
  NSTextField *field = [notification object];
  NSString *key = (field == windowWidthField) ? WindowWidth : WindowHeight;

  if ([self _storeSizeFromField:field forKey:key]) {
    [self _save];
  }
}

- (void)controlTextDidEndEditing:(NSNotification *)notification
{
  [self miscChanged:[notification object]];
}

/**** Font changing code ****/

static BOOL changingRTFFont = NO;

- (void)changeRichTextFont:(id)sender
{
  changingRTFFont = YES;
  [[richTextFontNameField window] makeFirstResponder:[richTextFontNameField window]];
  [[NSFontManager sharedFontManager] setSelectedFont:[values objectForKey:RichTextFont] isMultiple:NO];
  [[NSFontManager sharedFontManager] orderFrontFontPanel:self];
}

- (void)changePlainTextFont:(id)sender
{
  changingRTFFont = NO;
  [[richTextFontNameField window] makeFirstResponder:[richTextFontNameField window]];
  [[NSFontManager sharedFontManager] setSelectedFont:[values objectForKey:PlainTextFont] isMultiple:NO];
  [[NSFontManager sharedFontManager] orderFrontFontPanel:self];
}

- (void)changeFont:(id)fontManager
{
  NSString *key = changingRTFFont ? RichTextFont : PlainTextFont;
  NSTextField *field = changingRTFFont ? richTextFontNameField : plainTextFontNameField;

  [values setObject:[fontManager convertFont:[values objectForKey:key]] forKey:key];
  showFontInField([values objectForKey:key], field);
  [self _save];
}

/**** Code to deal with defaults ****/

+ (NSMutableDictionary *)_preferencesFromDefaults
{
  NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
  NSMutableDictionary *dict = [NSMutableDictionary dictionaryWithCapacity:16];
  NSArray *boolKeys = [NSArray arrayWithObjects:RichText, DeleteBackup,
    AppendBOM, ShowPageBreaks, SaveFilesWritable, OpenPanelFollowsMainWindow, nil];
  NSArray *intKeys = [NSArray arrayWithObjects:WindowWidth, WindowHeight,
    PlainTextEncoding, TabWidth, ForegroundLayoutToIndex, nil];
  NSEnumerator *e;
  NSString *key;
  id value;

  e = [boolKeys objectEnumerator];
  while ((key = [e nextObject]) != nil) {
    value = [defaults objectForKey:key];
    [dict setObject:(value ? [NSNumber numberWithBool:[value boolValue]]
                           : [defaultValues() objectForKey:key])
             forKey:key];
  }
  e = [intKeys objectEnumerator];
  while ((key = [e nextObject]) != nil) {
    value = [defaults objectForKey:key];
    [dict setObject:(value ? [NSNumber numberWithInt:[value intValue]]
                           : [defaultValues() objectForKey:key])
             forKey:key];
  }
  [dict setObject:[NSFont userFontOfSize:0.0] forKey:RichTextFont];
  [dict setObject:[NSFont userFixedPitchFontOfSize:0.0] forKey:PlainTextFont];
  return dict;
}

/* Values equal to the built-in defaults are removed rather than stored,
 * so a later change of a default reaches users who never touched it. */
- (void)_save
{
  NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
  NSEnumerator *e = [values keyEnumerator];
  NSString *key;
  id value;

  while ((key = [e nextObject]) != nil) {
    value = [values objectForKey:key];
    /* NSFont stores the user fonts itself; setting an unchanged one
     * would pin today's system font for good. */
    if ([key isEqualToString:RichTextFont]) {
      if (![value isEqual:[NSFont userFontOfSize:0.0]]) {
        [NSFont setUserFont:value];
      }
    } else if ([key isEqualToString:PlainTextFont]) {
      if (![value isEqual:[NSFont userFixedPitchFontOfSize:0.0]]) {
        [NSFont setUserFixedPitchFont:value];
      }
    } else if ([[defaultValues() objectForKey:key] isEqual:value]) {
      [defaults removeObjectForKey:key];
    } else {
      [defaults setObject:value forKey:key];
    }
  }
  if (![defaults synchronize]) {
    [NSException raise:NSInternalInconsistencyException
                format:@"Preferences could not be saved"];
  }
}

@end

/*

10/24/95 aozer	Created.

*/
