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
                               [NSNumber numberWithInt:UnknownStringEncoding], PlainTextEncodingForOpening,
                               [NSNumber numberWithBool:NO], IgnoreRichText,
                               [NSNumber numberWithBool:YES], PrintHeaderAndFooter,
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
- (void)_buildPanel;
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

+ (int)plainTextEncodingForOpening
{
  int encoding = [[self objectForKey:PlainTextEncodingForOpening] intValue];

  if (encoding == UnknownStringEncoding) {
    return NSUTF8StringEncoding;
  }
  return encoding;
}

/* Before UTF-8, plain text was written in a code page that went with the
   writer's language, and classic systems opened files in the one that goes
   with the user's first language. A language not listed has no such code
   page, so UnknownStringEncoding is returned and nothing else is tried. */
+ (int)legacyPlainTextEncoding
{
  static NSDictionary *encodings = nil;
  NSArray *languages;
  NSNumber *encoding;

  if (encodings == nil) {
    NSNumber *western = [NSNumber numberWithInt:NSWindowsCP1252StringEncoding];
    NSNumber *central = [NSNumber numberWithInt:NSWindowsCP1250StringEncoding];
    NSNumber *cyrillic = [NSNumber numberWithInt:NSWindowsCP1251StringEncoding];

    encodings = [[NSDictionary alloc] initWithObjectsAndKeys:
      western, @"English", western, @"German", western, @"French",
      western, @"Spanish", western, @"Italian", western, @"Dutch",
      western, @"Portuguese", western, @"Swedish", western, @"Danish",
      western, @"Norwegian", western, @"Finnish", western, @"Icelandic",
      western, @"Catalan",
      central, @"Polish", central, @"Czech", central, @"Slovak",
      central, @"Hungarian", central, @"Slovenian", central, @"Croatian",
      central, @"Romanian",
      cyrillic, @"Russian", cyrillic, @"Ukrainian", cyrillic, @"Bulgarian",
      [NSNumber numberWithInt:NSWindowsCP1253StringEncoding], @"Greek",
      [NSNumber numberWithInt:NSWindowsCP1254StringEncoding], @"Turkish",
      [NSNumber numberWithInt:NSShiftJISStringEncoding], @"Japanese",
      [NSNumber numberWithInt:NSKoreanEUCStringEncoding], @"Korean",
      [NSNumber numberWithInt:NSBig5StringEncoding], @"TraditionalChinese",
      nil];
  }
  languages = [[NSUserDefaults standardUserDefaults] stringArrayForKey:@"NSLanguages"];
  if ([languages count] == 0) {
    return UnknownStringEncoding;
  }
  encoding = [encodings objectForKey:[languages objectAtIndex:0]];
  if (encoding == nil) {
    return UnknownStringEncoding;
  }
  return [encoding intValue];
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
  [ignoreRichTextButton release];
  [printHeaderAndFooterButton release];
  [openingEncodingPopup release];
  [panel release];
  [values release];
  [super dealloc];
}

- (NSDictionary *)preferences
{
  return values;
}

- (void)showPanel:(id)sender
{
  if (panel == nil) {
    if (![NSBundle loadNibNamed:@"Preferences" owner:self]) {
      [NSException raise:NSInternalInconsistencyException
                  format:@"Preferences.gorm could not be loaded"];
    }
    panel = [[richTextFontNameField window] retain];
    LocalizeWindow(panel);
    [self _buildPanel];
    [panel setExcludedFromWindowsMenu:YES];
    [panel setMenu:nil];
    [self updateUI];
    [panel center];
  }
  [panel makeKeyAndOrderFront:nil];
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

/* Margins inside a tab, between its boxes, and inside the boxes made here. */
#define TabInset 12.0
#define BoxGap 8.0
#define BoxPadding 8.0

static NSBox *EnclosingBox(NSView *view)
{
  NSView *box = view;

  while (box != nil && ![box isKindOfClass:[NSBox class]]) {
    box = [box superview];
  }
  if (box == nil) {
    [NSException raise:NSInternalInconsistencyException
                format:@"Preferences.gorm no longer has a box around %@", view];
  }
  return (NSBox *)box;
}

static NSButton *Switch(NSString *title, id target)
{
  NSButton *button = [[[NSButton alloc] initWithFrame:NSMakeRect(0, 0, 10, 18)] autorelease];

  [button setButtonType:NSSwitchButton];
  [button setTitle:title];
  [button setTarget:target];
  [button setAction:@selector(miscChanged:)];
  [button setRefusesFirstResponder:YES];
  [button sizeToFit];
  return button;
}

static NSTextField *Label(NSString *text, NSFont *font)
{
  NSTextField *label = [[[NSTextField alloc] initWithFrame:NSMakeRect(0, 0, 10, 18)] autorelease];

  [label setEditable:NO];
  [label setSelectable:NO];
  [label setBezeled:NO];
  [label setDrawsBackground:NO];
  [label setAlignment:NSRightTextAlignment];
  [label setFont:font];
  [label setStringValue:text];
  [label sizeToFit];
  return label;
}

/* A box that looks like those of the interface file. */
static NSBox *Box(NSBox *model, NSString *title, NSSize contentSize)
{
  NSBox *box = [[[NSBox alloc] initWithFrame:NSMakeRect(0, 0, 100, 100)] autorelease];

  [box setTitle:title];
  [box setTitlePosition:[model titlePosition]];
  [box setBorderType:[model borderType]];
  [box setTitleFont:[model titleFont]];
  [box setContentViewMargins:[model contentViewMargins]];
  [box setFrameFromContentFrame:NSMakeRect(0, 0, contentSize.width, contentSize.height)];
  [box setFrameOrigin:NSZeroPoint];
  return box;
}

/* Changes the height of the content of the box, keeping its top. */
static void SetBoxContentHeight(NSBox *box, CGFloat height)
{
  NSRect frame = [box frame];
  CGFloat delta = height - NSHeight([[box contentView] frame]);

  frame.size.height += delta;
  frame.origin.y -= delta;
  [box setFrame:frame];
}

/* The boxes of one tab, top to bottom, in a view of the given width. */
static NSView *StackedBoxes(NSArray *boxes, CGFloat width, CGFloat height)
{
  NSView *view = [[[NSView alloc] initWithFrame:NSMakeRect(0, 0, width, height)] autorelease];
  CGFloat top = height - TabInset;

  for (NSBox *box in boxes) {
    [box removeFromSuperview];
    [box setFrameOrigin:NSMakePoint(TabInset, top - NSHeight([box frame]))];
    [view addSubview:box];
    top -= NSHeight([box frame]) + BoxGap;
  }
  return view;
}

static CGFloat StackHeight(NSArray *boxes)
{
  CGFloat height = 2 * TabInset - BoxGap;

  for (NSBox *box in boxes) {
    height += NSHeight([box frame]) + BoxGap;
  }
  return height;
}

/* The interface file holds one column of boxes with Revert, Set Default
 * and Ok buttons. Changes take effect as they are made, so the buttons go;
 * the options for opening, saving and printing that the classic editor
 * has are added, and the boxes are split between a New Document and an
 * Open and Save tab, as there they would not fit on the screen. */
- (void)_buildPanel
{
  NSView *content = [panel contentView];
  NSArray *subviews = [[[content subviews] copy] autorelease];
  NSBox *saveBox = EnclosingBox(deleteBackupMatrix);
  NSBox *formatBox = EnclosingBox(richTextMatrix);
  NSBox *fontsBox = EnclosingBox(richTextFontNameField);
  NSBox *sizeBox = EnclosingBox(windowWidthField);
  NSBox *encodingBox = EnclosingBox(plainTextEncodingPopup);
  CGFloat innerWidth = NSWidth([[saveBox contentView] frame]);
  CGFloat switchX = NSMinX([saveFilesWritableButton frame]);
  NSFont *labelFont = [NSFont systemFontOfSize:0];
  NSBox *openingBox, *printBox;
  NSArray *boxes, *newDocumentBoxes, *openAndSaveBoxes;
  NSArray *keep = [NSArray arrayWithObjects:richTextFontNameField,
                           plainTextFontNameField, nil];
  CGFloat width = 0;
  CGFloat height;
  NSTabView *tabs;
  NSSize tabsExtra;

  for (NSView *view in subviews) {
    if ([view isKindOfClass:[NSButton class]]
        && [(NSButton *)view target] == self
        && (sel_isEqual([(NSButton *)view action], @selector(revert:))
            || sel_isEqual([(NSButton *)view action], @selector(makeDefault:))
            || sel_isEqual([(NSButton *)view action], @selector(ok:)))) {
      [view removeFromSuperview];
    }
  }
  if ([[content subviews] count] != [subviews count] - 3) {
    [NSException raise:NSInternalInconsistencyException
                format:@"Preferences.gorm no longer has the three buttons"];
  }

  [saveBox setTitle:_(@"When Saving a File")];
  [formatBox setTitle:_(@"Format")];

  ignoreRichTextButton = [Switch(_(@"Ignore rich text commands in RTF files"), self) retain];
  openingBox = Box(saveBox, _(@"When Opening a File"),
                   NSMakeSize(innerWidth, NSHeight([ignoreRichTextButton frame]) + 2 * BoxPadding));
  [ignoreRichTextButton setFrameOrigin:NSMakePoint(switchX, BoxPadding)];
  [[openingBox contentView] addSubview:ignoreRichTextButton];

  printHeaderAndFooterButton = [Switch(_(@"Print header and footer"), self) retain];
  printBox = Box(saveBox, _(@"Printing"),
                 NSMakeSize(innerWidth, NSHeight([printHeaderAndFooterButton frame]) + 2 * BoxPadding));
  [printHeaderAndFooterButton setFrameOrigin:NSMakePoint(switchX, BoxPadding)];
  [[printBox contentView] addSubview:printHeaderAndFooterButton];

  /* Plain Text Encoding gets a pop-up for opening above the one for
   * saving, each with its label. */
  {
    NSTextField *openingLabel = Label(_(@"Opening files:"), labelFont);
    NSTextField *savingLabel = Label(_(@"Saving files:"), labelFont);
    NSRect popupFrame = [plainTextEncodingPopup frame];
    CGFloat labelWidth = MAX(NSWidth([openingLabel frame]), NSWidth([savingLabel frame]));
    CGFloat popupX = BoxPadding + labelWidth + 6;
    CGFloat bomHeight = NSHeight([appendBOMButton frame]);
    CGFloat savingY = BoxPadding + bomHeight + 6;
    CGFloat openingY = savingY + NSHeight(popupFrame) + 6;
    CGFloat labelOffset = floor((NSHeight(popupFrame) - NSHeight([savingLabel frame])) / 2);

    openingEncodingPopup = [[NSPopUpButton alloc] initWithFrame:popupFrame pullsDown:NO];
    [openingEncodingPopup setTarget:self];
    [openingEncodingPopup setAction:@selector(miscChanged:)];
    [openingEncodingPopup setRefusesFirstResponder:YES];
    [[encodingBox contentView] addSubview:openingEncodingPopup];
    [[encodingBox contentView] addSubview:openingLabel];
    [[encodingBox contentView] addSubview:savingLabel];
    SetBoxContentHeight(encodingBox, openingY + NSHeight(popupFrame) + BoxPadding);

    [openingLabel setFrame:NSMakeRect(BoxPadding, openingY + labelOffset, labelWidth, NSHeight([openingLabel frame]))];
    [savingLabel setFrame:NSMakeRect(BoxPadding, savingY + labelOffset, labelWidth, NSHeight([savingLabel frame]))];
    [openingEncodingPopup setFrame:NSMakeRect(popupX, openingY, innerWidth - popupX, NSHeight(popupFrame))];
    [plainTextEncodingPopup setFrame:NSMakeRect(popupX, savingY, innerWidth - popupX, NSHeight(popupFrame))];
    [appendBOMButton setFrameOrigin:NSMakePoint(popupX, BoxPadding)];
  }

  /* Translations are often longer than the English the interface file is
   * sized for; all boxes take the width of the widest. */
  newDocumentBoxes = [NSArray arrayWithObjects:formatBox, fontsBox, sizeBox, printBox, nil];
  openAndSaveBoxes = [NSArray arrayWithObjects:openingBox, saveBox, encodingBox, nil];
  boxes = [newDocumentBoxes arrayByAddingObjectsFromArray:openAndSaveBoxes];
  for (NSBox *box in boxes) {
    CGFloat border = NSWidth([box frame]) - NSWidth([[box contentView] frame]);
    CGFloat right = 0;

    FitContentsToText([[box contentView] subviews], keep);
    /* The controls made here may reach past their box from the start;
     * the pop-ups take whatever width the box has. */
    for (NSView *view in [[box contentView] subviews]) {
      if (![view isKindOfClass:[NSPopUpButton class]]) {
        right = MAX(right, NSMaxX([view frame]));
      }
    }
    width = MAX(width, MAX(NSWidth([box frame]), right + BoxPadding + border));
  }
  for (NSBox *box in boxes) {
    NSRect frame = [box frame];

    frame.size.width = width;
    [box setFrame:frame];
  }
  /* The pop-ups reach to the right edge of their box, less the padding. */
  for (NSPopUpButton *popup in [NSArray arrayWithObjects:openingEncodingPopup,
                                        plainTextEncodingPopup, nil]) {
    NSRect frame = [popup frame];

    frame.size.width = NSWidth([[encodingBox contentView] frame]) - NSMinX(frame) - BoxPadding;
    [popup setFrame:frame];
  }

  width += 2 * TabInset;
  height = MAX(StackHeight(newDocumentBoxes), StackHeight(openAndSaveBoxes));
  tabs = [[[NSTabView alloc] initWithFrame:NSMakeRect(0, 0, 400, 400)] autorelease];
  tabsExtra = NSMakeSize(400 - NSWidth([tabs contentRect]), 400 - NSHeight([tabs contentRect]));
  for (NSArray *tab in [NSArray arrayWithObjects:newDocumentBoxes, openAndSaveBoxes, nil]) {
    NSTabViewItem *item = [[[NSTabViewItem alloc] initWithIdentifier:nil] autorelease];

    [item setLabel:(tab == newDocumentBoxes) ? _(@"New Document") : _(@"Open and Save")];
    [item setView:StackedBoxes(tab, width, height)];
    [tabs addTabViewItem:item];
  }
  [tabs setFrame:NSMakeRect(ContentSideMargin, ContentBottomMargin,
                            width + tabsExtra.width, height + tabsExtra.height)];
  [content addSubview:tabs];
  [panel setContentSize:NSMakeSize(NSWidth([tabs frame]) + 2 * ContentSideMargin,
                                    NSHeight([tabs frame]) + ContentTopMargin
                                    + ContentBottomMargin)];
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
  [ignoreRichTextButton setState:[[values objectForKey:IgnoreRichText] boolValue]];
  [printHeaderAndFooterButton setState:[[values objectForKey:PrintHeaderAndFooter] boolValue]];
  SetUpEncodingPopupButton(openingEncodingPopup,
                           [[values objectForKey:PlainTextEncodingForOpening] intValue],
                           _(@"Automatic"));
  SetUpEncodingPopupButton(plainTextEncodingPopup,
                           [[values objectForKey:PlainTextEncoding] intValue],
                           _(@"Automatic (UTF-8)"));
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
  [values setObject:[NSNumber numberWithInt:[[openingEncodingPopup selectedItem] tag]]
             forKey:PlainTextEncodingForOpening];
  [values setObject:[NSNumber numberWithBool:[ignoreRichTextButton state] == NSOnState]
             forKey:IgnoreRichText];
  [values setObject:[NSNumber numberWithBool:[printHeaderAndFooterButton state] == NSOnState]
             forKey:PrintHeaderAndFooter];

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
  [panel makeFirstResponder:panel];
  [[NSFontManager sharedFontManager] setSelectedFont:[values objectForKey:RichTextFont] isMultiple:NO];
  [[NSFontManager sharedFontManager] orderFrontFontPanel:self];
}

- (void)changePlainTextFont:(id)sender
{
  changingRTFFont = NO;
  [panel makeFirstResponder:panel];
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
    AppendBOM, ShowPageBreaks, SaveFilesWritable, OpenPanelFollowsMainWindow,
    IgnoreRichText, PrintHeaderAndFooter, nil];
  NSArray *intKeys = [NSArray arrayWithObjects:WindowWidth, WindowHeight,
    PlainTextEncoding, PlainTextEncodingForOpening, TabWidth,
    ForegroundLayoutToIndex, nil];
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
