/*
  Document.m
  Copyright (c) 1995-1996, NeXT Software, Inc.
  All rights reserved.
  Author: Ali Ozer

  You may freely copy, distribute and reuse the code in this example.
  NeXT disclaims any warranty of any kind, expressed or implied,
  as to its fitness for any particular use.

  Document object for Edit...
*/

#include <math.h>
#include <float.h>
#include <stdio.h> // for NULL

#include <Foundation/NSArray.h>
#include <Foundation/NSBundle.h>
#include <Foundation/NSGeometry.h>
#include <Foundation/NSNotification.h>
#include <Foundation/NSString.h>

#include <AppKit/NSButtonCell.h>
#include <AppKit/NSColor.h>
#include <AppKit/NSFont.h>
#include <AppKit/NSLayoutManager.h>
#include <AppKit/NSPopUpButton.h>
#include <AppKit/NSPrintInfo.h>
#include <AppKit/NSScrollView.h>
#include <AppKit/NSTextStorage.h>
#include <AppKit/NSTextView.h>
#include <AppKit/NSView.h>
#include <AppKit/NSWindow.h>

#import "Document.h"
#import "MultiplePageView.h"
#import "TextView.h"
#import "Localization.h"
#import "Preferences.h"

@interface Document ()
- (void)_configureTextView:(NSTextView *)textView;
- (NSSize)_standardViewSize;
- (void)showWindow;
- (void)_setRichTextAndMarkEdited:(BOOL)flag;
- (void)_chooseAndAttachFiles;
- (void)_convertForAttachingSheetDidEnd:(NSWindow *)sheet returnCode:(NSInteger)returnCode contextInfo:(void *)contextInfo;
- (BOOL)_reloadFromDocumentFileWithEncoding:(int)encoding;
@end

static NSWindow* _lastMainWindow;
static NSUInteger lastUntitledNumber = 0;

NSString *
UntitledDocumentTitle(NSUInteger number)
{
  if (number <= 1) {
    return _(@"Untitled");
  }
  return [NSString stringWithFormat:_(@"Untitled %lu"), (unsigned long)number];
}

/* libs-base names Undo and Redo in few languages; TextEdit's own table
 * has every language TextEdit ships. */
@interface DocumentUndoManager : NSUndoManager
@end

@implementation DocumentUndoManager

- (NSString *)undoMenuTitleForUndoActionName:(NSString *)name
{
  if ([name length] == 0) {
    return _(@"Undo");
  }
  return [NSString stringWithFormat:_(@"Undo %@"), name];
}

- (NSString *)redoMenuTitleForUndoActionName:(NSString *)name
{
  if ([name length] == 0) {
    return _(@"Redo");
  }
  return [NSString stringWithFormat:_(@"Redo %@"), name];
}

@end

@implementation Document

+ (Document*) lastActiveDocument 
{
  return (Document*)[_lastMainWindow delegate];
}

- (void)setupInitialTextViewSharedState
{
  NSTextView *textView = [self firstTextView];
  [textView setUsesFontPanel:YES];
  [self _configureTextView:textView];
  [self setRichText:[[Preferences objectForKey:RichText] boolValue]];
}

/* Every page in Wrap to Page mode has its own text view, so each new one
 * is set up here. */
- (void)_configureTextView:(NSTextView *)textView
{
  [textView setEditable:!isReadOnly];
  [textView setAllowsUndo:YES];
  [textView setUsesFindPanel:YES];
  [textView setDelegate:self];
}

- (NSUndoManager *)undoManager
{
  return undoManager;
}

- (void)undo:(id)sender
{
  [undoManager undo];
}

- (void)redo:(id)sender
{
  [undoManager redo];
}

- (id)init
{
  NSLayoutManager *layoutManager;

  self = [super init];
  textStorage = [[NSTextStorage alloc] init];
  undoManager = [[DocumentUndoManager alloc] init];

  if (![NSBundle loadNibNamed:@"Document" owner:self]) {
    [NSException raise:NSInternalInconsistencyException
                format:@"Document.gorm could not be loaded"];
  }

  fileObserver = [[FileObserver alloc] initWithDelegate:self];

  layoutManager = [[NSLayoutManager alloc] init];
  [textStorage addLayoutManager:layoutManager];
  [layoutManager setDelegate:self];
  [layoutManager release];

  encodingIfPlainText = [Preferences plainTextEncoding];

  // This gives us our first view
  [self setHasMultiplePages:[[Preferences objectForKey:ShowPageBreaks] boolValue]];

  // This ensures the first view gets set up correctly
  [self setupInitialTextViewSharedState];

  [[self window] setDelegate:self];

  [self setViewSize:[self _standardViewSize]];

  potentialSaveDirectory = nil;
  documentInfo = [[NSMutableDictionary alloc] init];
  return self;
}

- (id)initWithPath:(NSString *)filename
          encoding:(int)encoding
             error:(NSError **)error
{
  if (!(self = [self init])) {
    return nil;
  }

  if (filename && ![self loadFromPath:filename encoding:encoding error:error]) {
    [self release];
    return nil;
  }

  if (filename) {
    [Document setLastOpenSavePanelDirectory:[filename stringByDeletingLastPathComponent]];
  }

  [[self firstTextView] setSelectedRange:NSMakeRange(0, 0)];
  [self setDocumentName:filename];
  return self;
}

+ (BOOL)openUntitled
{
  Document *document = [[self alloc] initWithPath:nil encoding:UnknownStringEncoding error:NULL];

  if (document) {
    [document setPotentialSaveDirectory:[Document openSavePanelDirectory]];
    [document setDocumentName:nil];
    [document showWindow];
    return YES;
  }
  else {
    return NO;
  }
}

+ (BOOL)openDocumentWithPath:(NSString *)filename
                    encoding:(int)encoding
                       error:(NSError **)error
{
  Document *document = [self documentForPath:filename];

  if (!document) {
    document = [[self alloc] initWithPath:filename encoding:encoding error:error];
  }

  if (document) {
    [document noteRecentDocument];
    [document doForegroundLayoutToCharacterIndex:
                      [[Preferences objectForKey:ForegroundLayoutToIndex] intValue]];
    [document showWindow];
    return YES;
  } 
  else {
    return NO;
  }
}

- (NSWindow *) frontmostDocumentWindow
{
  NSEnumerator *e = [[NSApp orderedWindows] objectEnumerator];
  NSWindow *w;

  while ((w = [e nextObject]) != nil) {
    if (w != [self window] && [w isVisible] && [[w delegate] isKindOfClass:[Document class]]) {
      return w;
    }
  }
  return nil;
}

- (void) showWindow 
{
  NSWindow* window = [self window];
  if ([window isVisible]) {
    [window makeKeyAndOrderFront:self];
  }
  else {
    [window makeFirstResponder:[self firstTextView]];

    NSWindow *front = [self frontmostDocumentWindow];
    if (front) {
      // Down and to the right of the front document, keeping this window's
      // size: the first call puts it where the front one is and returns the
      // next spot in the cascade, kept on the screen.
      NSPoint topLeft = NSMakePoint(NSMinX([front frame]), NSMaxY([front frame]));

      [window cascadeTopLeftFromPoint:[window cascadeTopLeftFromPoint:topLeft]];
    }
    else {
      [window setFrameUsingName:@"document_window"];
      [window setFrameAutosaveName:@"document_window"];
    }

    [window makeKeyAndOrderFront:self];
  }
}

/*
  Clear the delegates of the text views and window, then release all
  resources and go away...
*/
- (void) dealloc
{
  NSNotificationCenter *center = [NSNotificationCenter defaultCenter];

  [center removeObserver:self
                    name:NSTextStorageDidProcessEditingNotification
                  object:[self textStorage]];

  [[self firstTextView] setDelegate:nil];
  [[self window] setDelegate:nil];
  [documentName release];
  [textStorage release];
  [printInfo release];
  [fileObserver release];
  [undoManager release];
  [documentInfo release];
  [super dealloc];
}

/* The size of the text area of a new window: a page in Wrap to Page,
 * otherwise as many characters and lines as Preferences asks for. */
- (NSSize)_standardViewSize
{
  NSFont  *font;
  NSSize  size;
  NSGlyph nGlyph = 'n';
  CGFloat linePadding;

  if ([self hasMultiplePages]) {
    return [[scrollView documentView] pageRectForPageNumber:0].size;
  }
  font = [Preferences objectForKey:[self isRichText] ? RichTextFont : PlainTextFont];
  if ([font screenFont] != nil) {
    font = [font screenFont];
  }
  /* The width of an n suits proportional fonts better than the widest
   * glyph does. */
  if ([font glyphIsEncoded:nGlyph]) {
    size.width = [font advancementForGlyph:nGlyph].width;
  } else {
    size.width = [font maximumAdvancement].width;
  }
  linePadding = [[[self firstTextView] textContainer] lineFragmentPadding];
  size.width = ceil(size.width * [[Preferences objectForKey:WindowWidth] intValue]
                    + linePadding * 2.0);
  size.height = ceil([font boundingRectForFont].size.height)
    * [[Preferences objectForKey:WindowHeight] intValue];
  return size;
}

- (NSTextView *)firstTextView
{
  return [[self layoutManager] firstTextView];
}

- (NSSize)viewSize
{
  return [scrollView contentSize];
}

- (void)setViewSize:(NSSize)size
{
  NSWindow	*window = [scrollView window];
  NSRect	origWindowFrame = [window frame];

  [window setContentSize:
            [NSScrollView frameSizeForContentSize:size
                            hasHorizontalScroller:[scrollView hasHorizontalScroller]
                              hasVerticalScroller:[scrollView hasVerticalScroller]
                                       borderType:[scrollView borderType]]];

  [window setFrameTopLeftPoint:NSMakePoint(origWindowFrame.origin.x, NSMaxY (origWindowFrame))];
}

/*
  This method causes the text to be laid out in the foreground (approximately)
  up to the indicated character index.
*/
- (void)doForegroundLayoutToCharacterIndex:(unsigned)loc
{
  unsigned int	len;

  if (loc > 0 && (len = [[self textStorage] length]) > 0) {
    NSRange glyphRange;

    if (loc >= len)
      loc = len - 1;

    // Find out which glyph index the desired character index corresponds to
    glyphRange = [[self layoutManager]
                   glyphRangeForCharacterRange:NSMakeRange (loc, 1)
                          actualCharacterRange:NULL];

    /*
      Now cause layout by asking a question which has to determine
      where the glyph is
    */
    if (glyphRange.location > 0) {
      [[self layoutManager] textContainerForGlyphAtIndex:glyphRange.location - 1
                                          effectiveRange:NULL];
    }
  }
}

+ (NSString *)cleanedUpPath:(NSString *)filename
{
  NSString	*resolvedSymlinks = [filename stringByResolvingSymlinksInPath];

  if ([resolvedSymlinks length] > 0) {
    NSString	*standardized = [resolvedSymlinks stringByStandardizingPath];

    return [standardized length] ? standardized : resolvedSymlinks;
  }

  return filename;
}

- (void) setDocumentName:(NSString *)filename
{
  [documentName autorelease];

  if (filename) {
    documentName = [[filename stringByResolvingSymlinksInPath] copy];
    /* The title is the file name alone, as in the Windows menu and the
     * unsaved changes sheet; the folder stays reachable through the
     * represented file instead of the "name  --  folder" form. */
    [[self window] setRepresentedFilename:documentName];
    [[self window] setTitle:[self displayName]];
  } else {
    /* The number is kept for the life of the document, so a window that
     * becomes untitled again, or is retitled, keeps its place in the
     * sequence. */
    if (untitledNumber == 0) {
      untitledNumber = ++lastUntitledNumber;
    }
    [[self window] setTitle:UntitledDocumentTitle(untitledNumber)];
    documentName = nil;
  }
}

/* TextEdit does not use NSDocument, but the shared document controller
 * still owns the Open Recent menu and opens its items through
 * -application:openFile:, so recording the file there is all it takes. */
- (void) noteRecentDocument
{
  [[NSDocumentController sharedDocumentController]
    noteNewRecentDocumentURL:[NSURL fileURLWithPath:documentName]];
}

- (NSString *)documentName
{
  return documentName;
}

- (void)setPotentialSaveDirectory:(NSString *)nm
{
  if (![[Preferences objectForKey:OpenPanelFollowsMainWindow] boolValue])
    return;

  [potentialSaveDirectory autorelease];
  potentialSaveDirectory = [nm copy];
}

- (NSString *)potentialSaveDirectory
{
  if (![[Preferences objectForKey:OpenPanelFollowsMainWindow] boolValue])
    return NSHomeDirectory();

  return potentialSaveDirectory;
}

- (void)setDocumentEdited:(BOOL)flag
{
  if (flag != isDocumentEdited) {
    isDocumentEdited = flag;
    [[self window] setDocumentEdited:isDocumentEdited];
  }
}

- (BOOL)isDocumentEdited
{
  return isDocumentEdited;
}

- (NSTextStorage *)textStorage
{
  return textStorage;
}

- (NSWindow *)window
{
  return [[self firstTextView] window];
}

- (NSLayoutManager *)layoutManager
{
  return [[textStorage layoutManagers] objectAtIndex:0];
}

- (void)setPrintInfo:(NSPrintInfo *)anObject
{
  if (printInfo == anObject
      || [[printInfo dictionary] isEqual:[anObject dictionary]])
    return;

  [printInfo autorelease];
  printInfo = [anObject copy];

  if ([self hasMultiplePages]) {
    unsigned int	cnt;
    unsigned int	numberOfPages = [self numberOfPages];
    MultiplePageView	*pagesView = [scrollView documentView];
    NSArray		*textContainers = [[self layoutManager] textContainers];

    [pagesView setPrintInfo: printInfo];
		
    for (cnt = 0; cnt < numberOfPages; cnt++) {
      NSRect		textFrame = [pagesView documentRectForPageNumber:cnt];
      NSTextContainer	*textContainer = [textContainers objectAtIndex:cnt];

      [textContainer setContainerSize:textFrame.size];
      [[textContainer textView] setFrame:textFrame];
    }
  }
}

- (NSPrintInfo *)printInfo {
    if (!printInfo) {
        printInfo = [[NSPrintInfo sharedPrintInfo] copy];
        [printInfo setHorizontalPagination:NSFitPagination];
        [printInfo setHorizontallyCentered:NO];
        [printInfo setVerticallyCentered:NO];
    }
    return printInfo;
}

/* Multiple page related code */

- (unsigned int)numberOfPages
{
  if (hasMultiplePages) {
    return [[scrollView documentView] numberOfPages];
  } else {
    return 1;
  }
}

- (BOOL)hasMultiplePages
{
  return hasMultiplePages;
}

- (void)addPage
{
  unsigned int		numberOfPages = [self numberOfPages];
  MultiplePageView	*pagesView = [scrollView documentView];
  NSSize 		textSize = [pagesView documentSizeInPage];
  NSTextContainer	*textContainer;
  NSTextView		*textView;

  [pagesView setNumberOfPages:numberOfPages + 1];
  textContainer = [[NSTextContainer alloc] initWithContainerSize:textSize];
  textView = [[TextView alloc]
               initWithFrame:[pagesView documentRectForPageNumber:numberOfPages]
               textContainer:textContainer];

  [textView setHorizontallyResizable:NO];
  [textView setVerticallyResizable:NO];
  [pagesView addSubview:textView];
  [[self layoutManager] addTextContainer:textContainer];
  [self _configureTextView:textView];
  [textView release];
  [textContainer release];
}

- (void)removePage
{
  unsigned int		numberOfPages = [self numberOfPages];
  NSArray		*textContainers = [[self layoutManager] textContainers];
  MultiplePageView	*pagesView = [scrollView documentView];
  NSTextContainer	*lastContainer;

  [pagesView setNumberOfPages:numberOfPages - 1];
  lastContainer = [textContainers objectAtIndex:[textContainers count] - 1];
  [[lastContainer textView] removeFromSuperview];
  [[lastContainer layoutManager] removeTextContainerAtIndex:[textContainers count] - 1];
}

/*
  This method determines whether the document has multiple pages or not.
  It can be called at any time.
*/	 
- (void)setHasMultiplePages:(BOOL)flag
{
  hasMultiplePages = flag;

  if (hasMultiplePages) {
    NSTextView		*textView = [self firstTextView];
    MultiplePageView	*pagesView = [[MultiplePageView alloc] init];

    [scrollView setDocumentView:pagesView];

    [pagesView setPrintInfo:[self printInfo]];

    // MF: Add the first new page before we remove the old container so we can
    // avoid losing all the shared text view state.
    [self addPage];

    if (textView) {
      [[self layoutManager] removeTextContainerAtIndex:0];
    }

    [scrollView setHasHorizontalScroller:YES];

  } else {
    NSSize		size = [scrollView contentSize];
    NSTextContainer	*textContainer = [[NSTextContainer alloc] initWithContainerSize:NSMakeSize(size.width, FLT_MAX)];
    NSTextView		*textView = [[TextView alloc] initWithFrame:NSMakeRect(0.0, 0.0, size.width, size.height)
                                                        textContainer:textContainer];

    // Insert the single container as the first container in the layout manager
    // before removing the existing pages in order to preserve the shared view state.
    [[self layoutManager] insertTextContainer:textContainer atIndex:0];

    if ([[scrollView documentView] isKindOfClass:[MultiplePageView class]]) {
      NSArray		*textContainers = [[self layoutManager] textContainers];
      unsigned int	cnt = [textContainers count];

      while (cnt-- > 1) {
        [[self layoutManager] removeTextContainerAtIndex:cnt];
      }
    }

    [textContainer setWidthTracksTextView:YES];
    [textContainer setHeightTracksTextView:NO];	// Not really necessary
    [textView setHorizontallyResizable:NO];	// Not really necessary
    [textView setVerticallyResizable:YES];
    [textView setAutoresizingMask: NSViewWidthSizable];
#ifndef GNUSTEP
    [textView setMinSize:size]; // Will be adjusted by the autoresizing...
#else
    [textView setMinSize:NSMakeSize(0, 0)]; // is necessary on GNUstep
#endif
    [textView setMaxSize:NSMakeSize(FLT_MAX, FLT_MAX)]; // Will be adjusted

    /*
      The next line should cause the multiple page view and everything
      else to go away
    */
    [scrollView setDocumentView:textView];
    [scrollView setHasHorizontalScroller:NO];

    [self _configureTextView:textView];

    [textView release];
    [textContainer release];
  }
  [[scrollView window] makeFirstResponder:[self firstTextView]];
}

/* Outlet methods */

- (void)setScrollView:(id)anObject
{
  scrollView = anObject;

  [scrollView setHasVerticalScroller:YES];
  [scrollView setHasHorizontalScroller:NO];
  [[scrollView contentView] setAutoresizesSubviews:YES];
}
		
static NSPopUpButton *encodingPopupButton = nil;
static NSView *encodingAccessory = nil;

+ (void)loadEncodingPopupButton:(NSPopUpButton *)anObject
{
}

/* Outlet method... */
+ (void)setEncodingPopupButton:(id)anObject
{
  encodingPopupButton = [anObject retain];
  [self loadEncodingPopupButton:encodingPopupButton];
}

/* Outlet method... */
+ (void)setEncodingAccessory:(id)anObject
{
  encodingAccessory = [anObject retain];
}

/*
  The accessory is shared by the Open and Save panels, so the pop-up is
  set up anew for each, as SetUpEncodingPopupButton describes.
*/
+ (NSView *)encodingAccessory:(int)encoding
               automaticTitle:(NSString *)automaticTitle
{
  if (!encodingAccessory) {
    if (![NSBundle loadNibNamed:@"EncodingAccessory" owner:self]) {
      [NSException raise:NSInternalInconsistencyException
                  format:@"EncodingAccessory.gorm could not be loaded"];
    }
    LocalizeView(encodingAccessory);
  }

  SetUpEncodingPopupButton(encodingPopupButton, encoding, automaticTitle);
  return encodingAccessory;
}

- (void)removeAttachments
{
  NSTextStorage	*attrString = [self textStorage];
  unsigned int	loc = 0;
  unsigned int	end = [attrString length];

  [attrString beginEditing];

  while (loc < end) {
    // Run through the string in terms of attachment runs
    NSRange		attachmentRange; // Attachment attribute run
    NSTextAttachment	*attachment;

    attachment = [attrString attribute:NSAttachmentAttributeName
                               atIndex:loc
                 longestEffectiveRange:&attachmentRange
                               inRange:NSMakeRange(loc, end - loc)];
    
    if (attachment) {
      // If attachment, make sure it's valid
      unichar	ch = [[attrString string] characterAtIndex:loc];

      if (ch == NSAttachmentCharacter) {
        [attrString replaceCharactersInRange:NSMakeRange(loc, 1)
                                  withString:@""];
        end = [attrString length]; // New length
      }
      else {
        loc++; // Just skip over the current character...
      }
    }
    else {
      loc = NSMaxRange(attachmentRange);
    }
  }
  [attrString endEditing];
}

/*
  The hyphenation methods are added to NSLayoutManager in OPENSTEP 4.2. Given
  that we'd like the app to keep on running against earlier versions of
  OPENSTEP, we make all hyphenation-related calls check to see if they are
  implemented.
*/
static BOOL hyphenationSupported(void)
{
  return [NSLayoutManager instancesRespondToSelector:@selector(setHyphenationFactor:)];
}

- (void) setHyphenationFactor:(float)factor 
{
  if (hyphenationSupported())
    [[self layoutManager] setHyphenationFactor:factor];
}

- (float) hyphenationFactor
{
  return hyphenationSupported() ? [[self layoutManager] hyphenationFactor] : 0.0;
}

/* The font and paragraph style every character of a plain text document
 * has, and that new text in a rich text document starts with. */
- (NSDictionary *) _textAttributesForRichText:(BOOL)flag
{
  return [NSDictionary dictionaryWithObjectsAndKeys:
                         [Preferences objectForKey:(flag ? RichTextFont : PlainTextFont)],
                         NSFontAttributeName,
                         [NSParagraphStyle defaultParagraphStyle],
                         NSParagraphStyleAttributeName,
                         nil];
}

/* Everything that goes with being rich or plain text except the
 * attributes of the text itself, so a document whose text was built
 * elsewhere does not have to edit all of it again. */
- (void) _setUpForRichText:(BOOL)flag
{
  NSTextView           *view = [self firstTextView];
  NSNotificationCenter *center = [NSNotificationCenter defaultCenter];

  isRichText = flag;

  /* Tab stops are only adjusted in plain text. */
  [center removeObserver:self
                    name:NSTextStorageDidProcessEditingNotification
                  object:textStorage];
  if (!isRichText)
    {
      [self removeAttachments];
      [center addObserver:self
                 selector:@selector(textStorageDidProcessEditing:)
                     name:NSTextStorageDidProcessEditingNotification
                   object:textStorage];
    }

  [view setRichText:isRichText];
  [view setUsesRuler:isRichText];	// If NO, get rid of the ruler
  [view setImportsGraphics:isRichText];
  [view setTypingAttributes:[self _textAttributesForRichText:isRichText]];
}

/*
  Doesn't check to see if the prev value is the same! Otherwise the
  first time doesn't work.
*/
- (void) setRichText:(BOOL)flag
{
  NSTextView   *view = [self firstTextView];
  NSDictionary *textAttributes = [self _textAttributesForRichText:flag];

  [self _setUpForRichText:flag];

  if ([textStorage length])
    {
      if ([view shouldChangeTextInRange:NSMakeRange(0, [textStorage length])
                      replacementString:nil]) {
        [textStorage setAttributes:textAttributes range:NSMakeRange(0, [textStorage length])];
        [view didChangeText];
      }
    }

  [view setTypingAttributes:textAttributes];
}

- (BOOL) isRichText
{
  return isRichText;
}

/* User commands... */

- (void) printDocumentUsingPrintPanel:(BOOL)uiFlag
{
  NSPrintOperation *op;

  op = [NSPrintOperation printOperationWithView:[scrollView documentView]
                                      printInfo:[self printInfo]];
  /* The operation prints with its own copy of the info, so the title
   * does not stay in the document's page setup. */
  if ([[Preferences objectForKey:PrintHeaderAndFooter] boolValue]) {
    [[[op printInfo] dictionary] setObject:[self displayName]
                                    forKey:PrintHeaderTitleKey];
  }
  [op setShowPanels:uiFlag];
  [op runOperation];
}

- (void) printDocument:(id)sender
{
  [self printDocumentUsingPrintPanel:YES];
}

- (void) toggleRich:(id)sender
{
  if (isRichText && ([textStorage length] > 0)) {
    NSBeginAlertSheet(_(@"Convert this document to plain text?"),
                      _(@"OK"), _(@"Cancel"), nil,
                      [self window], self,
                      @selector(_makePlainTextSheetDidEnd:returnCode:contextInfo:),
                      NULL, NULL,
                      @"%@", _(@"Making a rich text document plain will lose all text styles (such as fonts and colors) and attachments."));
    return;
  }
  [self _setRichTextAndMarkEdited:!isRichText];
}

- (void) _makePlainTextSheetDidEnd:(NSWindow *)sheet
                        returnCode:(NSInteger)returnCode
                       contextInfo:(void *)contextInfo
{
  [sheet orderOut:nil];
  if (returnCode == NSAlertDefaultReturn) {
    [self _setRichTextAndMarkEdited:NO];
  }
}

/* The document keeps its file: the next Save asks for a name with an
 * extension that fits the new format. */
- (void) _setRichTextAndMarkEdited:(BOOL)flag
{
  [self setRichText:flag];
  [self setDocumentEdited:YES];
}

NSArray *DocumentInfoKeys(void)
{
  return [NSArray arrayWithObjects:
    NSAuthorDocumentAttribute, NSCompanyDocumentAttribute,
    NSCopyrightDocumentAttribute, NSTitleDocumentAttribute,
    NSSubjectDocumentAttribute, NSKeywordsDocumentAttribute,
    NSCommentDocumentAttribute, nil];
}

- (NSDictionary *) documentInfo
{
  return documentInfo;
}

- (void) setDocumentInfoValue:(id)value forKey:(NSString *)key
{
  id old = [documentInfo objectForKey:key];

  if (value == old || [value isEqual:old]) {
    return;
  }
  if (value == nil) {
    [documentInfo removeObjectForKey:key];
  } else {
    [documentInfo setObject:value forKey:key];
  }
  [self setDocumentEdited:YES];
}

- (BOOL) isReadOnly
{
  return isReadOnly;
}

- (void) setReadOnly:(BOOL)flag
{
  isReadOnly = flag;
  for (NSTextContainer *container in [[self layoutManager] textContainers]) {
    [[container textView] setEditable:!flag];
  }
}

/* Rich text keeps the setting in its file, so changing it there is a
 * change to save; plain text cannot hold it. */
- (void) toggleReadOnly:(id)sender
{
  [self setReadOnly:!isReadOnly];
  if (isRichText) {
    [self setDocumentEdited:YES];
  }
}

- (void) togglePageBreaks:(id)sender
{
  [self setHasMultiplePages:![self hasMultiplePages]];
}

- (void) runPageLayout:(id)sender
{
  NSPrintInfo  *tempPrintInfo = [[self printInfo] copy];
  NSPageLayout *pageLayout = [NSPageLayout pageLayout];
  int          runResult;

  runResult = [pageLayout runModalWithPrintInfo:tempPrintInfo];
  if (runResult == NSOKButton)
    {
      [self setPrintInfo:tempPrintInfo];
    }

  [tempPrintInfo release];
}

- (void) revert:(id)sender
{
  if (documentName == nil) {
    return;
  }
  NSBeginAlertSheet([NSString stringWithFormat:
                      _(@"Do you want to revert to the most recently saved version of the document \"%@\"?"),
                      [self displayName]],
                    _(@"Revert"), _(@"Cancel"), nil,
                    [self window], self,
                    @selector(_revertSheetDidEnd:returnCode:contextInfo:),
                    NULL, NULL,
                    @"%@", _(@"Your current changes will be lost."));
}

- (void) _revertSheetDidEnd:(NSWindow *)sheet
                 returnCode:(NSInteger)returnCode
                contextInfo:(void *)contextInfo
{
  [sheet orderOut:nil];
  if (returnCode != NSAlertDefaultReturn) {
    return;
  }
  if (![self _reloadFromDocumentFileWithEncoding:encodingIfPlainText]) {
    NSBeginAlertSheet([NSString stringWithFormat:
                        _(@"The document \"%@\" could not be reverted."),
                        [self displayName]],
                      _(@"OK"), nil, nil,
                      [self window], nil, NULL, NULL, NULL,
                      @"%@", _(@"The saved version could not be read."));
    return;
  }
}

/* Loading clears the undo stack: it refers to ranges of the text being
 * replaced, and undoing into the new text would corrupt it. */
- (BOOL) _reloadFromDocumentFileWithEncoding:(int)encoding
{
  if (![self loadFromPath:documentName encoding:encoding error:NULL]) {
    return NO;
  }
  [[self firstTextView] setSelectedRange:NSMakeRange(0, 0)];
  return YES;
}

/* Goes through the window's close button, so an edited document asks
 * whether to save its changes first. */
- (void) close:(id)sender
{
  [[self window] performClose:sender];
}

- (void) saveAs:(id)sender
{
  [self saveDocument: YES];
}

- (void) save:(id)sender
{
  [self saveDocument: NO];
}

/* Attachments only exist in rich text, so a plain text document asks
 * before it is converted. */
- (void) chooseAndAttachFiles:(id)sender
{
  if (isRichText) {
    [self _chooseAndAttachFiles];
    return;
  }
  NSBeginAlertSheet(_(@"Convert this document to rich text?"),
                    _(@"Convert"), _(@"Cancel"), nil,
                    [self window], self,
                    @selector(_convertForAttachingSheetDidEnd:returnCode:contextInfo:),
                    NULL, NULL,
                    @"%@", _(@"Files can only be attached to rich text. The document keeps its text and gets the rich text font."));
}

- (void) _convertForAttachingSheetDidEnd:(NSWindow *)sheet
                              returnCode:(NSInteger)returnCode
                             contextInfo:(void *)contextInfo
{
  [sheet orderOut:nil];
  if (returnCode != NSAlertDefaultReturn) {
    return;
  }
  [self _chooseAndAttachFiles];
}

/* A plain text document becomes rich text only once there is something
 * to attach. */
- (void) _chooseAndAttachFiles
{
  NSOpenPanel *panel = [NSOpenPanel openPanel];
  NSTextView *textView = [self firstTextView];
  NSMutableAttributedString *attachments;
  NSString *unreadable = nil;
  NSRange selectionRange;

  [panel setCanChooseDirectories:YES];
  [panel setAllowsMultipleSelection:YES];
  if ([panel runModal] != NSOKButton) {
    return;
  }

  attachments = [[[NSMutableAttributedString alloc] init] autorelease];
  for (NSString *path in [panel filenames]) {
    NSFileWrapper *wrapper = [[[NSFileWrapper alloc] initWithPath:path] autorelease];
    NSTextAttachment *attachment;

    if (wrapper == nil) {
      unreadable = path;
      break;
    }
    attachment = [[[NSTextAttachment alloc] initWithFileWrapper:wrapper] autorelease];
    [attachments appendAttributedString:
                   [NSAttributedString attributedStringWithAttachment:attachment]];
  }
  if (unreadable != nil) {
    NSBeginAlertSheet([NSString stringWithFormat:
                        _(@"The file \"%@\" could not be attached."),
                        [unreadable lastPathComponent]],
                      _(@"OK"), nil, nil,
                      [self window], nil, NULL, NULL, NULL,
                      @"%@", _(@"It could not be read. No files were attached."));
    return;
  }

  if (!isRichText) {
    [self _setRichTextAndMarkEdited:YES];
  }
  selectionRange = [textView selectedRange];
  if ([textView shouldChangeTextInRange:selectionRange replacementString:[attachments string]]) {
    [[textView textStorage] replaceCharactersInRange:selectionRange withAttributedString:attachments];
    [textView didChangeText];
    [undoManager setActionName:_(@"Attach Files")];
  }
}

+ (void) openWithEncodingAccessory:(BOOL)flag
{
  NSOpenPanel *panel = [NSOpenPanel openPanel];

  if (flag) {
    [panel setAccessoryView:
             [self encodingAccessory:[[Preferences objectForKey:PlainTextEncodingForOpening] intValue]
                      automaticTitle:_(@"Automatic")]];
  }

  [panel setAllowsMultipleSelection:YES];
  [panel setDirectory:[Document openSavePanelDirectory]];

  if ([panel runModal]) {
    NSArray *filenames = [panel filenames];
    unsigned cnt, numFiles = [filenames count];

    for (cnt = 0; cnt < numFiles; cnt++)
      {
        NSString *filename = [filenames objectAtIndex: cnt];

        NSError *error = nil;

        if (![Document openDocumentWithPath:filename
                                   encoding:(flag ? [[encodingPopupButton selectedItem] tag]
                                                  : UnknownStringEncoding)
                                      error:&error]
            && ![Document presentOpenError:error moreToOpen:(cnt + 1 < numFiles)]) {
          break;
        }
      }
  }
}

+ (BOOL) presentOpenError:(NSError *)error moreToOpen:(BOOL)moreToOpen
{
  NSInteger choice = NSRunAlertPanel([error localizedDescription],
                                     @"%@",
                                     moreToOpen ? _(@"Continue") : _(@"OK"),
                                     moreToOpen ? _(@"Stop") : nil,
                                     nil,
                                     [error localizedRecoverySuggestion]);

  return choice != NSAlertAlternateReturn;
}

+ (void) open:(id)sender
{
  [self openWithEncodingAccessory:YES];
}

- (NSString *) displayName
{
  if (documentName) {
    return [documentName lastPathComponent];
  }
  return UntitledDocumentTitle(untitledNumber);
}

- (void) canCloseDocumentWithDelegate:(id)delegate
                  shouldCloseSelector:(SEL)shouldCloseSelector
                          contextInfo:(void *)contextInfo
{
  NSInvocation *reply;

  if (!isDocumentEdited) {
    ((void (*)(id, SEL, id, BOOL, void *))[delegate methodForSelector:shouldCloseSelector])
      (delegate, shouldCloseSelector, self, YES, contextInfo);
    return;
  }

  /* The sheet is taken down before its answer is acted on, so that a
   * Save panel the answer may need is not stacked on top of it. */
  reply = [NSInvocation invocationWithMethodSignature:
             [delegate methodSignatureForSelector:shouldCloseSelector]];
  [reply setTarget:delegate];
  [reply setSelector:shouldCloseSelector];
  [reply setArgument:&self atIndex:2];
  [reply setArgument:&contextInfo atIndex:4];
  [reply retainArguments];

  [[self window] makeKeyAndOrderFront:nil];
  NSBeginAlertSheet([NSString stringWithFormat:
                      _(@"Do you want to save the changes you made in the document \"%@\"?"),
                      [self displayName]],
                    _(@"Save"), _(@"Don't Save"), _(@"Cancel"),
                    [self window], self,
                    @selector(_saveChangesSheetDidEnd:returnCode:contextInfo:),
                    NULL, [reply retain],
                    @"%@", _(@"Your changes will be lost if you don't save them."));
}

- (void) _saveChangesSheetDidEnd:(NSWindow *)sheet
                      returnCode:(NSInteger)returnCode
                     contextInfo:(void *)contextInfo
{
  NSInvocation *reply = [(NSInvocation *)contextInfo autorelease];
  BOOL shouldClose;

  [sheet orderOut:nil];

  if (returnCode == NSAlertDefaultReturn) {
    shouldClose = [self saveDocument:NO];
  }
  else {
    shouldClose = (returnCode == NSAlertAlternateReturn);
  }
  [reply setArgument:&shouldClose atIndex:3];
  [reply invoke];
}

/*
  Saves the document. Puts up save panel if necessary or if showSavePanel
  is YES. Returns NO if the user cancels the save...
*/
- (BOOL) saveDocument:(BOOL)showSavePanel
{
  NSString	*nameForSaving = [self documentName];
  int			encodingForSaving;
  BOOL		haveToChangeType = NO;
  BOOL		showEncodingAccessory = NO;
		
  if ([self isRichText]) {
    if (nameForSaving
        && [[nameForSaving pathExtension] isEqualToString: @"rtfd"]) {
      encodingForSaving = RichTextWithGraphicsStringEncoding;
    } else {
      encodingForSaving = [textStorage containsAttachments] ? RichTextWithGraphicsStringEncoding : RichTextStringEncoding;
    }
  } else {
    NSString	*string = [textStorage string];

    showEncodingAccessory = YES;
    encodingForSaving = encodingIfPlainText;
    if ((encodingForSaving != UnknownStringEncoding)
        && ![string canBeConvertedToEncoding: encodingForSaving]) {
      haveToChangeType = YES;
      encodingForSaving = UnknownStringEncoding;
    }
    if (encodingForSaving == UnknownStringEncoding) {
      /* UTF-8 can write any text, so it is where a document goes that
       * the preferred encoding cannot hold. */
      encodingForSaving = [Preferences plainTextEncoding];
      if (![string canBeConvertedToEncoding: encodingForSaving]) {
        encodingForSaving = NSUTF8StringEncoding;
      }

      if (haveToChangeType) {
        NSRunAlertPanel([NSString stringWithFormat:
                                    _(@"The document can no longer be saved as %@."),
                                  [NSString localizedNameOfStringEncoding: encodingIfPlainText]],
                        _(@"It contains characters that %@ cannot represent. Choose another encoding, such as %@."),
                        _(@"OK"),
                        nil,
                        nil,
                        [NSString localizedNameOfStringEncoding: encodingIfPlainText],
                        [NSString localizedNameOfStringEncoding: encodingForSaving]);
      }
    }
  }

  /* A document whose format changed since it was opened, for instance by
   * Make Plain Text, would otherwise be written under an extension that
   * names the old format; the Save panel offers the fitting name. */
  if (nameForSaving) {
    NSString *fittingName = FileNameForSavingInFormat(nameForSaving, encodingForSaving);

    if (![fittingName isEqualToString:nameForSaving]) {
      nameForSaving = fittingName;
      showSavePanel = YES;
    }
  }

  while (1) {
    if (!nameForSaving || haveToChangeType || showSavePanel) {
      if (![self getDocumentName: &nameForSaving
                        encoding: (haveToChangeType || showEncodingAccessory) ? &encodingForSaving : NULL
                         oldName: nameForSaving
                     oldEncoding: encodingForSaving])
        return NO; /* Cancelled */
    }

    if ([self saveToPath: nameForSaving	encoding: encodingForSaving
              updateFilenames: YES]) {

      [Document setLastOpenSavePanelDirectory: [nameForSaving stringByDeletingLastPathComponent]];

      if (![self isRichText])
        encodingIfPlainText = encodingForSaving;

      [self setDocumentName: nameForSaving];
      [self setDocumentEdited: NO];
      [self noteRecentDocument];
      return YES;

    } else {
      /* The Save panel comes up again with the name that failed, so a
       * different folder or name can be chosen for it. */
      NSRunAlertPanel([NSString stringWithFormat:
                                  _(@"The document \"%@\" could not be saved as \"%@\"."),
                                [self displayName], [nameForSaving lastPathComponent]],
                      @"%@", _(@"OK"), nil, nil,
                      _(@"You may not have permission to write to its folder, or the disk may be full."));
      showSavePanel = YES;
    }
  }
  return YES;
}

/*
  Puts up a save panel to get a final name from the user. If the user cancels,
  returns NO. If encoding is non-NULL, puts up the encoding accessory.
*/
- (BOOL) getDocumentName:(NSString **)newName
                encoding:(int *)encodingForSaving
                 oldName:(NSString *)oldName
             oldEncoding:(int)encoding
{
  NSSavePanel	*panel = [NSSavePanel savePanel];

  switch (encoding) {
  case RichTextStringEncoding:
    [panel setRequiredFileType:@"rtf"];
    [panel setTitle: _(@"Save RTF")];
    encodingForSaving = NULL;
    break;

  case RichTextWithGraphicsStringEncoding:
    [panel setRequiredFileType: @"rtfd"];
    [panel setTitle: _(@"Save RTFD")];
    encodingForSaving = NULL;
    break;

  default:
    [panel setTitle: _(@"Save Plain Text")];

    if (encodingForSaving) {
      unsigned int	cnt;

      [panel setAccessoryView: [[self class]
					  encodingAccessory: *encodingForSaving
					     automaticTitle: nil]];

      for (cnt = 0; cnt < [encodingPopupButton numberOfItems]; cnt++) {
        int encoding = [[encodingPopupButton itemAtIndex: cnt] tag];
        if ((encoding != UnknownStringEncoding)
            && ![[textStorage string]
									canBeConvertedToEncoding: encoding]) {
          [[encodingPopupButton itemAtIndex: cnt] setEnabled: NO];
        }
      }
    }
    break;
  }

  if (potentialSaveDirectory) {
    [Document setLastOpenSavePanelDirectory: potentialSaveDirectory];
  }

  if (oldName ? [panel runModalForDirectory: [oldName stringByDeletingLastPathComponent]
                                       file: [oldName lastPathComponent]]
      : [panel runModalForDirectory: [Document openSavePanelDirectory]
                               file: @""]) {
    *newName = [panel filename];

    if (potentialSaveDirectory) {
      [self setPotentialSaveDirectory:nil];
    }
    if (encodingForSaving)
      *encodingForSaving = [[encodingPopupButton selectedItem] tag];

    return YES;
  } else {
    return NO;
  }
}

/* A file changed by another program is read again, unless the user has
 * changes of their own that it would overwrite. */
- (void) observedFileModifiedAtPath:(NSString*) path
{
  if (documentName && !isDocumentEdited) {
    [self _reloadFromDocumentFileWithEncoding:documentEncoding];
  }
}

/* Window delegation messages */

- (void) windowDidBecomeMain:(NSNotification *)notification 
{
  _lastMainWindow = [self window];
}

/* Zoom shows the whole width of the text, as a new window does, and as
 * many lines as fit on the screen. */
- (NSRect) _zoomedFrameForWindow:(NSWindow *)window inFrame:(NSRect)screenFrame
{
  NSRect current = [window frame];
  NSSize contentSize = [NSScrollView frameSizeForContentSize:[self _standardViewSize]
                                       hasHorizontalScroller:[scrollView hasHorizontalScroller]
                                         hasVerticalScroller:[scrollView hasVerticalScroller]
                                                  borderType:[scrollView borderType]];
  NSRect frame = [window frameRectForContentRect:
                           NSMakeRect(0, 0, contentSize.width, contentSize.height)];

  frame.size.width = MIN(NSWidth(frame), NSWidth(screenFrame));
  frame.size.height = NSHeight(screenFrame);
  frame.origin.y = NSMinY(screenFrame);
  /* The window stays where it is unless that would push it off screen. */
  frame.origin.x = MAX(NSMinX(screenFrame),
                       MIN(NSMinX(current), NSMaxX(screenFrame) - NSWidth(frame)));
  return frame;
}

static BOOL FramesMatch(NSRect a, NSRect b)
{
  return fabs(NSMinX(a) - NSMinX(b)) < 2 && fabs(NSMinY(a) - NSMinY(b)) < 2
    && fabs(NSWidth(a) - NSWidth(b)) < 2 && fabs(NSHeight(a) - NSHeight(b)) < 2;
}

/* AppKit returns from Zoom only to the frame saved under the window's
 * autosave name, which every document window shares. Each window keeps
 * its own frame instead and offers it as the target once zoomed. */
- (NSRect) windowWillUseStandardFrame:(NSWindow *)window
                         defaultFrame:(NSRect)defaultFrame
{
  NSRect zoomed = [self _zoomedFrameForWindow:window inFrame:defaultFrame];

  if (!NSIsEmptyRect(unzoomedFrame) && FramesMatch([window frame], zoomed)) {
    return unzoomedFrame;
  }
  return zoomed;
}

- (BOOL) windowShouldZoom:(NSWindow *)window toFrame:(NSRect)newFrame
{
  if (FramesMatch(newFrame, unzoomedFrame)) {
    unzoomedFrame = NSZeroRect;
  } else {
    unzoomedFrame = [window frame];
  }
  return YES;
}

- (BOOL) windowShouldClose:(id)sender
{
  if (!isDocumentEdited) {
    return YES;
  }
  [self canCloseDocumentWithDelegate:self
                 shouldCloseSelector:@selector(_document:shouldClose:contextInfo:)
                         contextInfo:NULL];
  return NO;
}

- (void) _document:(Document *)document
       shouldClose:(BOOL)shouldClose
       contextInfo:(void *)contextInfo
{
  if (shouldClose) {
    [[self window] close];
  }
}

- (void) windowWillClose:(NSNotification *)notification
{
  NSWindow	*window = [self window];
  
  if (_lastMainWindow == window) {
    _lastMainWindow = nil;
  }

  [fileObserver invalidate];

  [window setDelegate: nil];
  [self release];
}

//============================================================================ 
//   Text view delegation messages
//============================================================================
- (NSUndoManager *)undoManagerForTextView:(NSTextView *)view
{
  return undoManager;
}

- (void) textDidChange:(NSNotification *)aNot
{
  if (!isDocumentEdited) {
    [self setDocumentEdited: YES];
  }
}

- (void) textViewDidChangeSelection:(NSNotification *)aNot
{
  NSTextView *tview = [aNot object];
  if ([tview selectedRange].length > 0) isSelecting = YES;
  else isSelecting = NO;
}

- (void)   textView: (NSTextView *)view
      clickedOnLink: (id)link
            atIndex: (NSInteger) index 
{
  if (index < [[self textStorage]length]) {
    NSWorkspace *ws = [NSWorkspace sharedWorkspace];
    [ws openURL:link];
  }
}

- (void)   textView: (NSTextView *)view
doubleClickedOnCell: (id <NSTextAttachmentCell>)cell
             inRect: (NSRect)rect
{
  NSFileManager *fm = [NSFileManager defaultManager];
  NSString      *name = [[[[cell attachment] fileWrapper] filename] lastPathComponent];
  BOOL	        success = NO;

  if (!name)    name = [[[cell attachment] fileWrapper] preferredFilename];

  if (name && documentName && ![name isEqualToString: @""] && ![documentName isEqualToString:@""]) {
    NSString	*fullPath = [documentName stringByAppendingPathComponent:name];

    if (![fm fileExistsAtPath: fullPath]) {
      NSRunAlertPanel([NSString stringWithFormat:
                                  _(@"The attachment \"%@\" could not be opened."), name],
                      @"%@", _(@"OK"), nil, nil,
                      _(@"Attachments can be opened once the document has been saved."));
      return;
    }

    success = [[NSWorkspace sharedWorkspace] openFile: fullPath];
    [fileObserver observeFile: fullPath];
  }

  if (!success) {
    NSBeep ();
  }
}

- (void)textView:(NSTextView *)view
     draggedCell:(id <NSTextAttachmentCell>)cell
          inRect:(NSRect)rect
           event:(NSEvent *)event
{
  NSString	*name = [[[cell attachment] fileWrapper] filename];
  BOOL		success = NO;

  if (name && documentName && ![name isEqualToString:@""] && ![documentName isEqualToString:@""]) {
    NSString *fullPath = [documentName stringByAppendingPathComponent:name];
    NSImage *image = nil;

    if ([cell isKindOfClass:[NSCell class]])
      image = [(NSCell *)cell image];		/* Cheezy; should really draw the cell into an image... */
    if (!image)
      image = [[NSWorkspace sharedWorkspace] iconForFile:fullPath];

    if (image) {
      NSSize			cellSizeInBaseCoords = [view convertSize: rect.size toView: nil];
      NSSize			imageSize = [image size];
      NSPasteboard	*pasteboard = [NSPasteboard pasteboardWithName:NSDragPboard];

      [pasteboard declareTypes: [NSArray arrayWithObject: NSFilenamesPboardType] owner: nil];
      [pasteboard setPropertyList: [NSArray arrayWithObject: fullPath]
                          forType: NSFilenamesPboardType];

      if (!NSEqualSizes (cellSizeInBaseCoords, imageSize)) {
        NSPoint	mouseDownLocation = [view convertPoint: [event locationInWindow] fromView: nil];
        rect.origin.x = mouseDownLocation.x - (imageSize.width - floor (imageSize.width/4.0));
        rect.origin.y = mouseDownLocation.y - (imageSize.height - floor (imageSize.height/4.0));
      } else {
        /*
          We need to pass the image origin which means we need to
          unflip the rect we're getting.
        */
        rect.origin.y += rect.size.height;
      }

      [view dragImage: image at: rect.origin offset: NSZeroSize
                event: event pasteboard: pasteboard source: self slideBack: YES];

      success = YES;
    }
  }

  if (!success) {
    NSBeep ();
  }
}

- (unsigned long) draggingSourceOperationMaskForLocal:(BOOL)flag
{
  return NSDragOperationGeneric | NSDragOperationCopy;
}

//============================================================================ 
//   Layout manager delegation message
//============================================================================ 

- (void)            layoutManager:(NSLayoutManager *)layoutManager
didCompleteLayoutForTextContainer:(NSTextContainer *)textContainer
                            atEnd:(BOOL)layoutFinishedFlag
{
  if ([self hasMultiplePages]) {
    NSArray *containers = [layoutManager textContainers];

    /*
      Either layout is not finished, or it is but there are glyphs
      laid nowhere.
    */
    if (!layoutFinishedFlag || !textContainer) {
      NSTextContainer *lastContainer = [containers lastObject];

      if (!textContainer || textContainer == lastContainer) {
        /*
          Add a new page only if the newly full container is the
          last container or the nowhere container.
        */
        [self addPage];
      }
    } else {
      // Layout is done and it all fit.  See if we can axe some pages.
      unsigned int	lastUsedContainerIndex = [containers indexOfObjectIdenticalTo: textContainer];
      unsigned int	numContainers = [containers count];
      while (++lastUsedContainerIndex < numContainers) {
        [self removePage];
      }
    }
  }
}

//============================================================================ 
//   Text storage notification message
//============================================================================ 

static NSArray *
tabStopArrayForFontAndTabWidth (NSFont *font, unsigned tabWidth)
{
  static NSMutableArray	*array = nil;
  static float			currentWidthOfTab = -1;

  float			charWidth;
  float			widthOfTab;
  unsigned int	i;

  if ([font glyphIsEncoded: (NSGlyph) ' ']) {
    charWidth = [font advancementForGlyph: (NSGlyph) ' '].width;
  } else {
    charWidth = [font maximumAdvancement].width;
  }
  widthOfTab = (charWidth * tabWidth);

  if (!array) {
    array = [[NSMutableArray alloc] initWithCapacity: 100];
  }

  if (widthOfTab != currentWidthOfTab) {
    [array removeAllObjects];
    for (i = 1; i <= 100; i++) {
      NSTextTab *tab = [[NSTextTab alloc] initWithType: NSLeftTabStopType location: widthOfTab * i];
      [array addObject: tab];
      [tab release];
    }
    currentWidthOfTab = widthOfTab;
  }

  return array;
}

- (void) textStorageDidProcessEditing:(NSNotification *)notification
{
  NSTextStorage	*theTextStorage = [notification object];
  NSString		*string = [theTextStorage string];

  if ([string length] > 0) {
    /*
      Generally NSTextStorage's attached to plain text NSTextViews only
      have one font, but this is not generally true.  To ensure the
      tabstops are uniform throughout the document we always base them
      on the font of the first character in the NSTextStorage.
    */
    NSFont *font = [theTextStorage attribute: NSFontAttributeName atIndex: 0 effectiveRange: NULL];

    /*
      Substitute a screen font if the layout manager will do so for
      display.
    */
    // MF: printing will probably be an issue here...
    font = [[self layoutManager] substituteFontForFont: font];
    if ([font isFixedPitch]) {
      unsigned int	tabWidth = [[Preferences objectForKey: TabWidth] intValue];
      NSArray			*desiredTabStops = tabStopArrayForFontAndTabWidth (font, tabWidth);
      NSRange			editedRange = [theTextStorage editedRange];
      NSRange			eRange;

      NSParagraphStyle		*paraStyle;
      NSMutableParagraphStyle	*newStyle;

      editedRange = [string lineRangeForRange: editedRange];

      /*
        We will traverse the edited range by paragraphs, fixing the
        paragraph styles
      */
      while (editedRange.length > 0) {
        paraStyle = [theTextStorage attribute: NSParagraphStyleAttributeName
                                      atIndex: editedRange.location
                        longestEffectiveRange: &eRange
                                      inRange: editedRange];

        if (!paraStyle) {
          paraStyle = [NSParagraphStyle defaultParagraphStyle];
        }

        eRange = NSIntersectionRange (editedRange, eRange);

        if (![[paraStyle tabStops] isEqual: desiredTabStops]) {
          // Make sure we don't change stuff outside editedRange.
          newStyle = [paraStyle mutableCopy];
          [newStyle setTabStops: desiredTabStops];
          [theTextStorage addAttribute: NSParagraphStyleAttributeName
                                 value: newStyle
                                 range: eRange];
          [newStyle release];
        }

        if (NSMaxRange (eRange) < NSMaxRange (editedRange)) {
          editedRange.length = NSMaxRange (editedRange) - NSMaxRange (eRange);
          editedRange.location = NSMaxRange (eRange);
        } else {
          editedRange = NSMakeRange (NSMaxRange (editedRange), 0);
        }
      }
    }
  }
}

/*
  Return the document in the specified window.
*/
+ (Document *) documentForWindow:(NSWindow *)window
{
  id delegate = [window delegate];

  if (delegate && [delegate isKindOfClass: [Document class]])
    return delegate;

  return nil;
}

/*
  Return an existing document...
*/
+ (Document *) documentForPath:(NSString *)filename
{
  NSArray			*windows = [[NSApplication sharedApplication] windows];
  unsigned int	cnt;
  unsigned int	numWindows = [windows count];

  filename = [self cleanedUpPath: filename];	/* Clean up the incoming path */

  for (cnt = 0; cnt < numWindows; cnt++) {
    Document	*document = [Document documentForWindow: [windows objectAtIndex: cnt]];
    NSString	*docName = [document documentName];	

    if (docName && [filename isEqual: [self cleanedUpPath: docName]])
      return document;
  }
  return nil;
}

+ (unsigned int) numberOfOpenDocuments
{
  NSArray			*windows = [[NSApplication sharedApplication] windows];
  unsigned int	cnt;
  unsigned int	numWindows = [windows count];
  unsigned int	numDocuments = 0;

  for (cnt = 0; cnt < numWindows; cnt++) {
    if ([Document documentForWindow: [windows objectAtIndex: cnt]])
      numDocuments++;
  }

  return numDocuments;
}

//============================================================================ 
// Menu validation: Arbitrary numbers to determine the state of the menu items
// whose titles change. Speeds up the validation... Not zero.
//============================================================================ 
#define TagForFirst 42
#define TagForSecond 43

static void
validateToggleItem (NSMenuItem *aCell, BOOL useFirst, 
                    NSString *first, NSString *second)
{
  if (useFirst) {
    if ([aCell tag] != TagForFirst) {
      [aCell setTitleWithMnemonic: first];
      [aCell setTag: TagForFirst];
#ifdef GNUSTEP
      [[aCell menu] sizeToFit];
#else
      [((NSMenu *)[[(NSCell *)aCell controlView] window]) sizeToFit];
#endif
    }
  } else {
    if ([aCell tag] != TagForSecond) {
      [aCell setTitleWithMnemonic: second];
      [aCell setTag: TagForSecond];
#ifdef GNUSTEP
      [[aCell menu] sizeToFit];
#else
      [((NSMenu *)[[(NSCell *)aCell controlView] window]) sizeToFit];
#endif
    }
  }
}

- (id)validRequestorForSendType:(NSString *)st
                     returnType:(NSString *)rt {
  if (!isSelecting && [documentName length]) {
    if ([st isEqual:NSFilenamesPboardType]) return self;
  }
  
  if ([rt isEqual:NSTIFFPboardType]) {
    return self;
  }

  return nil;
}

- (BOOL)writeSelectionToPasteboard:(NSPasteboard *)pb
                             types:(NSArray *)types {
  if (!isSelecting && [documentName length]) {
    [pb declareTypes:[NSArray arrayWithObject:NSFilenamesPboardType] owner:nil];
    [pb setPropertyList:[NSArray arrayWithObject:documentName] forType:NSFilenamesPboardType];
    return YES;
  } else {
    return NO;
  }
}

/* Menu validation */
- (BOOL) validateMenuItem:(NSMenuItem *)aCell
{
  SEL action = [aCell action];

  if (sel_isEqual(action, @selector(undo:))) {
    [aCell setTitle:[undoManager undoMenuItemTitle]];
    return [undoManager canUndo];
  }
  if (sel_isEqual(action, @selector(redo:))) {
    [aCell setTitle:[undoManager redoMenuItemTitle]];
    return [undoManager canRedo];
  }
  if (sel_isEqual(action, @selector(revert:))) {
    return documentName != nil && isDocumentEdited;
  }
  if (sel_isEqual(action, @selector(toggleRich:))) {
    validateToggleItem(aCell, [self isRichText], _(@"&Make Plain Text"), _(@"&Make Rich Text"));
    return !isReadOnly;
  }
  else if (sel_isEqual(action, @selector(toggleReadOnly:))) {
    validateToggleItem(aCell, isReadOnly, _(@"Allow Editing"), _(@"Prevent Editing"));
  }
  else if (sel_isEqual(action, @selector(chooseAndAttachFiles:))) {
    return !isReadOnly;
  }
  else if (sel_isEqual(action, @selector(togglePageBreaks:))) {
    validateToggleItem(aCell, [self hasMultiplePages], _(@"&Wrap to Window"), _(@"&Wrap to Page"));
  }
  return YES;
}

static NSString	*lastOpenSavePanelDir = nil;

/* Sets the directory in which a save was last done... */
+ (void) setLastOpenSavePanelDirectory:(NSString *)dir
{
  if (lastOpenSavePanelDir != dir) {
    [lastOpenSavePanelDir autorelease];
    lastOpenSavePanelDir = [dir copy];
  }
}

/* Returns the directory in which open/save panels should come up...*/
+ (NSString *) openSavePanelDirectory
{
  if ([[Preferences objectForKey: OpenPanelFollowsMainWindow] boolValue]) {
    Document *doc = [Document documentForWindow: [NSApp mainWindow]];

    if (doc && [doc documentName]) {
      return [[doc documentName] stringByDeletingLastPathComponent];
    } else if (doc && lastOpenSavePanelDir) {
      return lastOpenSavePanelDir;
    }
  } else if (lastOpenSavePanelDir) {
    return lastOpenSavePanelDir;
  }

  return NSHomeDirectory ();
}

@end

NSString *
FileNameForSavingInFormat(NSString *fileName, int encoding)
{
  NSString *extension = [[fileName pathExtension] lowercaseString];
  NSString *fittingExtension;

  if (encoding == RichTextStringEncoding) {
    fittingExtension = @"rtf";
  }
  else if (encoding == RichTextWithGraphicsStringEncoding) {
    fittingExtension = @"rtfd";
  }
  else if ([extension isEqualToString:@"rtf"] || [extension isEqualToString:@"rtfd"]) {
    fittingExtension = @"txt";
  }
  else {
    return fileName;
  }

  if ([extension isEqualToString:fittingExtension]) {
    return fileName;
  }
  return [[fileName stringByDeletingPathExtension] stringByAppendingPathExtension:fittingExtension];
}

/* Get list of supported encodings from the file Encodings.txt (containing
   comma-separated ints). 
   If the file doesn't exist, a default, built-in list is used. */
const int *
SupportedEncodings (void)
{
  static const int	*encodings = NULL;
  static const int	plainTextFileStringEncodingsSupported[] = {
    NSNEXTSTEPStringEncoding,
    NSISOLatin1StringEncoding,
    NSWindowsCP1252StringEncoding,
    NSMacOSRomanStringEncoding,
    NSISOLatin2StringEncoding,
    NSJapaneseEUCStringEncoding,
    NSUTF8StringEncoding,
    NSUnicodeStringEncoding,
    -1
  };

  if (!encodings) {
    NSString	*str = [[NSBundle mainBundle] pathForResource: @"Encodings" ofType: @"txt"];

    if (str && (str = [[NSString alloc] initWithContentsOfFile: str])) {
      unsigned int	numEncodings = 0;
      int				encoding;
      NSScanner		*scanner = [NSScanner scannerWithString:str];

      [scanner setCharactersToBeSkipped: [NSCharacterSet characterSetWithCharactersInString: @" ,\t"]];
      while ([scanner scanInt: &encoding])
        if ([NSString localizedNameOfStringEncoding: encoding])
          numEncodings++;

      if (numEncodings) {
        int *tmp = NSZoneMalloc (NULL, (numEncodings + 1) * sizeof (int));

        encodings = tmp;
        [scanner setScanLocation: 0];

        while ([scanner scanInt: tmp])
          if ([NSString localizedNameOfStringEncoding: *tmp])
            tmp++;

        *tmp = -1;
      }
      [str release];
    }

    if (!encodings)
      encodings = plainTextFileStringEncodingsSupported;		/* Default value... */
  }
  return encodings;
}

void
SetUpEncodingPopupButton (NSPopUpButton *popup, int selectedEncoding, NSString *automaticTitle)
{
  NSInteger automaticIndex = [popup indexOfItemWithTag:UnknownStringEncoding];
  NSInteger cnt;

  if ([popup numberOfItems] <= 1) {	/* not filled yet */
    const int *enc = SupportedEncodings();

    [popup removeAllItems];
    while (*enc != -1) {
      [popup addItemWithTitle:[NSString localizedNameOfStringEncoding:*enc]];
      [[popup lastItem] setTag:*enc];
      enc++;
    }
    automaticIndex = -1;
  }

  /* The accessory of the Open and Save panels is shared, and only Open
   * offers the automatic entry. */
  if (automaticTitle != nil && automaticIndex < 0) {
    [popup insertItemWithTitle:automaticTitle atIndex:0];
    [[popup itemAtIndex:0] setTag:UnknownStringEncoding];
  } else if (automaticTitle != nil) {
    [[popup itemAtIndex:automaticIndex] setTitle:automaticTitle];
  } else if (automaticIndex >= 0) {
    [popup removeItemAtIndex:automaticIndex];
  }

  for (cnt = [popup numberOfItems] - 1; cnt >= 0; cnt--) {
    id<NSMenuItem> item = [popup itemAtIndex:cnt];

    [item setEnabled:YES];
    if ([item tag] == selectedEncoding) {
      [popup selectItemAtIndex:cnt];
    }
  }
}

/*

  1/28/95 aozer	Created for Edit II.
  2/16/95 aozer	Added multiple page support.
  3/28/95 mferris Removed some old code and fixed firstTextView method to just call layout manager instead of doing it itself.
  4/11/95 aozer	Paper size read/write support
  8/16/95 aozer	Added plain text tabs (but they're semi broken)
  10/4/95 aozer	Combined open/save and open/save with encoding panels
  3/3/96 aozer	Got rid of page layout accessory
  Switched over to public RTF/attributed string API
  4/19/96 aozer	Foreground layout
  Create each document in its own zone
  8/29/96 rick	Added potentialSaveDirectory for untitled docs, to follow the main window at time the untitled doc is created
  11/7/96 aozer	Hyphenation support

*/
