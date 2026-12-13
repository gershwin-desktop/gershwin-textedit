/*
  Controller.m
  Copyright (c) 1995-1996, NeXT Software, Inc.
  All rights reserved.
  Author: Ali Ozer

  You may freely copy, distribute and reuse the code in this example.
  NeXT disclaims any warranty of any kind, expressed or implied,
  as to its fitness for any particular use.

  Central controller object for Edit...
*/

#import <Foundation/NSFileManager.h>
#import <AppKit/NSApplication.h>

#import "STScriptingSupport.h"

#import "Controller.h"
#import "Document.h"
#import "Preferences.h"
#import "Localization.h"
#import "StylesPanel.h"
#import "PropertiesPanel.h"

@interface Controller ()
- (NSArray *) _editedDocuments;
- (void) _reviewNextEditedDocument;
- (void) _enableOpenRecentMenu;
- (void) _moveCloseToDocumentMenu;
- (void) _arrangeDocumentMenu;
- (NSMenu *) _appMenu;
- (void) _addMenuSeparators;
- (void) _arrangeAppMenu;
- (void) _removeHyphenationMenuItem;
- (void) _arrangeFormatMenu;
- (void) _arrangeWindowMenu;
- (void) _arrangeEditMenu;
@end

/* GNUstep spells Shift-Command-S as the key "S" with Command alone, and
 * the menu bar shows only the modifier mask, so Save and Save As would
 * both read Command-S. The mask gains Shift for such keys; matching is
 * unchanged because the menu ignores Shift for letters. */
static void MarkShiftedKeys(NSMenu *menu)
{
  NSCharacterSet *upper = [NSCharacterSet uppercaseLetterCharacterSet];

  for (NSMenuItem *item in [menu itemArray]) {
    NSString *key = [item keyEquivalent];

    if ([key length] == 1 && [upper characterIsMember:[key characterAtIndex:0]]) {
      [item setKeyEquivalentModifierMask:
        [item keyEquivalentModifierMask] | NSShiftKeyMask];
    }
    if ([item hasSubmenu]) {
      MarkShiftedKeys([item submenu]);
    }
  }
}

@implementation Controller

/* A document editor stays open without documents, so New and Open are
 * still at hand; Gershwin otherwise quits an application with its last
 * window. */
- (BOOL)applicationShouldTerminateAfterLastWindowClosed:(NSApplication *)app
{
  return NO;
}

- (void)applicationDidFinishLaunching:(NSNotification *)note
{
  if ([NSApp isScriptingSupported]) {
    [NSApp initializeApplicationScripting];
  }

  [[StylesPanel sharedInstance] setStylesMenu:[stylesMenu submenu]];
}

- (NSArray *) _editedDocuments
{
  NSMutableArray *edited = [NSMutableArray array];

  for (NSWindow *window in [NSApp orderedWindows]) {
    Document *document = [Document documentForWindow:window];

    if (document && [document isDocumentEdited]) {
      [edited addObject:document];
    }
  }
  return edited;
}

- (NSApplicationTerminateReply) applicationShouldTerminate:(NSApplication *)app
{
  NSArray *edited = [self _editedDocuments];
  NSInteger choice;

  if ([edited count] == 0) {
    return NSTerminateNow;
  }

  /* A single document asks in its own sheet, as closing it would. */
  if ([edited count] > 1) {
    choice = NSRunAlertPanel(
      [NSString stringWithFormat:
                  _(@"You have %lu TextEdit documents with unsaved changes. Do you want to review these changes before quitting?"),
                (unsigned long)[edited count]],
      @"%@",
      _(@"Review Changes..."), _(@"Discard Changes"), _(@"Cancel"),
      _(@"If you don't review your documents, all your changes will be lost."));

    if (choice == NSAlertOtherReturn) {
      return NSTerminateCancel;
    }
    if (choice == NSAlertAlternateReturn) {
        return NSTerminateNow;
    }
  }

  [self _reviewNextEditedDocument];
  return NSTerminateLater;
}

/* Each answer comes from a sheet, so the documents are reviewed one after
 * the other from its reply, and the application quits after the last. */
- (void) _reviewNextEditedDocument
{
  Document *document = [[self _editedDocuments] firstObject];

  if (document == nil) {
    [NSApp replyToApplicationShouldTerminate:YES];
    return;
  }
  [document canCloseDocumentWithDelegate:self
                     shouldCloseSelector:@selector(_document:shouldCloseForQuit:contextInfo:)
                             contextInfo:NULL];
}

- (void) _document:(Document *)document
shouldCloseForQuit:(BOOL)shouldClose
       contextInfo:(void *)contextInfo
{
  if (!shouldClose) {
    [NSApp replyToApplicationShouldTerminate:NO];
    return;
  }
  /* Closing the window directly skips the question just answered. */
  [[document window] close];
  [self _reviewNextEditedDocument];
}

- (BOOL) application:(NSApplication *)sender openFile:(NSString *)filename
{
  NSError *error = nil;

  if (![Document openDocumentWithPath:filename
                             encoding:UnknownStringEncoding
                                error:&error]) {
    [Document presentOpenError:error moreToOpen:NO];
    return NO;
  }
  return YES;
}

/*
  This is like -application:openFile:, except the method deletes the
  file once it has been opened.
*/
- (BOOL) application:(NSApplication *)sender openTempFile:(NSString *)filename
{
  NSFileManager	*fm = [NSFileManager defaultManager];
  Document		*document;
  NSError		*error = nil;
  BOOL			tmp = [Document openDocumentWithPath: filename
                                            encoding: UnknownStringEncoding
                                               error: &error];

  if (!tmp) {
    [Document presentOpenError: error moreToOpen: NO];
  }

  document = [Document documentForPath: filename];
  if (document) {
    [document setDocumentEdited: YES];
    [document setDocumentName: nil];
    [fm removeFileAtPath: filename handler: nil];
  }
  return tmp;
}

/* NSApplication asks this only when launching opened no file, so options
   such as -NSLanguages no longer suppress the untitled document the way
   counting the command-line arguments did. */
- (BOOL) applicationShouldOpenUntitledFile:(NSApplication *)sender
{
  return YES;
}

- (BOOL) applicationOpenUntitledFile:(NSApplication *)sender
{
  return [Document openUntitled];
}

- (BOOL) application:(NSApplication *)sender printFile: (NSString *)filename
{
  BOOL		retval = NO;
  BOOL		releaseDoc = NO;
  Document	*document = [Document documentForPath: filename];
	
  if (!document) {
    NSError *error = nil;

    document = [[Document alloc] initWithPath: filename
                                     encoding: UnknownStringEncoding
                                        error: &error];
    if (document == nil) {
      [Document presentOpenError: error moreToOpen: NO];
    }
    releaseDoc = YES;
  }

  if (document) {
    BOOL	useUI = [NSPrintInfo defaultPrinter] ? NO : YES;

    [document printDocumentUsingPrintPanel: useUI];
    retval = YES;

    if (releaseDoc) {	// If we created it, we get rid of it.
      [document release];
    }
  }
  return retval;
}

- (void) createNew:(id)sender
{
  [Document openUntitled];
}

- (void) open:(id)sender
{
  [Document open:sender];
}

- (void) saveAll:(id)sender
{
  NSArray  *windows = [NSApp windows];
  unsigned count = [windows count];

  while (count--)
    {
      NSWindow *window = [windows objectAtIndex:count];
      Document *document = [Document documentForWindow:window];

      if (document && [document isDocumentEdited])
        {
          if (![document saveDocument:NO])
            return;
        }
    }
}

- (void) applicationWillFinishLaunching:(NSNotification *)not
{
  /* connect system Fonts menu to NSFontManager 
   * NextStep and Mac OS does this automagicaly as part of nib/xib loading process
   * once Gorm offers similar possibility, this code can be removed
   */
  NSMenu *f =[[[[[NSApp mainMenu] itemWithTitle:@"Format"] submenu] itemWithTitle:@"Font"] submenu];
  [[NSFontManager sharedFontManager] setFontMenu:f];

  // Add Undo/Redo to Edit menu
  NSMenu *editMenu = [[[NSApp mainMenu] itemWithTitle:@"Edit"] submenu];
  if (editMenu) {
    NSMenuItem *undoItem = [[NSMenuItem alloc] initWithTitle:@"Undo"
                                                      action:@selector(undo:)
                                               keyEquivalent:@"z"];
    NSMenuItem *redoItem = [[NSMenuItem alloc] initWithTitle:@"Redo"
                                                      action:@selector(redo:)
                                               keyEquivalent:@"Z"];
    [undoItem setTarget:self];
    [redoItem setTarget:self];
    [editMenu insertItem:undoItem atIndex:0];
    [editMenu insertItem:redoItem atIndex:1];
    [editMenu insertItem:[NSMenuItem separatorItem] atIndex:2];
    [undoItem release];
    [redoItem release];
  }

  NSMenu *findMenu = [[editMenu itemWithTitle:@"Find"] submenu];
  [Controller setUpFindMenu:findMenu];
  [self _enableOpenRecentMenu];
  [self _moveCloseToDocumentMenu];
  [self _arrangeDocumentMenu];
  [self _addMenuSeparators];
  [self _arrangeAppMenu];
  [self _removeHyphenationMenuItem];
  [self _arrangeFormatMenu];
  [self _arrangeWindowMenu];
  [self _arrangeEditMenu];
  /* Last: the steps above find the interface file's items by their
   * English titles. */
  LocalizeMenu([NSApp mainMenu]);
  MarkShiftedKeys([NSApp mainMenu]);
}

/* The interface file stores Open Recent without the action that opens a
 * submenu, and the menu disables an item that has no action, so the item
 * gets the action every other submenu item has. */
- (void) _enableOpenRecentMenu
{
  NSMenu *documentMenu = [[[NSApp mainMenu] itemWithTitle:@"Document"] submenu];
  NSMenuItem *recentItem = (NSMenuItem *)[documentMenu itemWithTitle:@"Open Recent"];

  [recentItem setTarget:documentMenu];
  [recentItem setAction:@selector(submenuAction:)];
}

/* Closing belongs with the other commands that act on the document, so
 * Command-W sits on Document > Close; Windows keeps only the commands
 * that arrange windows, and no shortcut is bound twice.
 */
- (void) _moveCloseToDocumentMenu
{
  NSMenu *mainMenu = [NSApp mainMenu];
  NSMenu *documentMenu = [[mainMenu itemWithTitle:@"Document"] submenu];
  NSMenu *windowsMenu = [[mainMenu itemWithTitle:@"Windows"] submenu];
  NSMenuItem *closeItem = (NSMenuItem *)[documentMenu itemWithTitle:@"Close"];
  NSInteger idx;

  if (closeItem == nil) {
    return;
  }
  [closeItem setKeyEquivalent:@"w"];
  [closeItem setKeyEquivalentModifierMask:NSCommandKeyMask];
  idx = [windowsMenu indexOfItemWithTitle:@"Close Window"];
  if (idx >= 0) {
    [windowsMenu removeItemAtIndex:idx];
  }
}

/* The Find items send the text view's own find panel action, which
 * reads the action from the item's tag, so the tags are set here from the
 * commands the items were made for rather than trusted from the model.
 * The text view then also enables each item, so Find Next waits for a
 * search string and Use Selection for Find for a selection. */
+ (void) setUpFindMenu:(NSMenu *)findMenu
{
  for (NSMenuItem *item in [findMenu itemArray]) {
    SEL action = [item action];
    NSInteger tag;
    NSString *title;

    if (sel_isEqual(action, @selector(orderFrontFindPanel:))) {
      tag = NSFindPanelActionShowFindPanel;
      title = _(@"Find...");
    }
    else if (sel_isEqual(action, @selector(findNext:))) {
      tag = NSFindPanelActionNext;
      title = _(@"Find Next");
    }
    else if (sel_isEqual(action, @selector(findPrevious:))) {
      tag = NSFindPanelActionPrevious;
      title = _(@"Find Previous");
      /* Find Previous is Find Next with Shift, and Command-D stays free. */
      [item setKeyEquivalent:@"G"];
    }
    else if (sel_isEqual(action, @selector(enterSelection:))) {
      tag = NSFindPanelActionSetFindString;
      title = _(@"Use Selection for Find");
    }
    else {
      if (sel_isEqual(action, @selector(jumpToSelection:))) {
        [item setTitle:_(@"Jump to Selection")];
        [item setAction:@selector(centerSelectionInVisibleArea:)];
      }
      continue;
    }
    [item setTitle:title];
    [item setTag:tag];
    [item setAction:@selector(performFindPanelAction:)];
  }
}

/* Document holds everything that acts on a whole document, in the order
 * of its life: create or open, then close and save, then print. Print
 * and Page Layout come here from the application and Format menus. Save
 * To and Reread are NeXT extras: Save As saves elsewhere, and
 * Revert to Saved reads the file again. */
- (void) _arrangeDocumentMenu
{
  NSMenu *mainMenu = [NSApp mainMenu];
  NSMenu *documentMenu = [[mainMenu itemWithTitle:@"Document"] submenu];
  NSMenu *formatMenu = [[mainMenu itemWithTitle:@"Format"] submenu];
  NSMenu *appMenu = [self _appMenu];
  NSArray *order = [NSArray arrayWithObjects:
    @"New", @"Open...", @"Open Recent", @"",
    @"Close", @"Save...", @"Save As...", @"Save All",
    @"Revert To Saved", @"",
    @"Show Properties", @"Page Layout...", @"Print...", nil];
  NSDictionary *renamed = [NSDictionary dictionaryWithObjectsAndKeys:
    _(@"Save"), @"Save...",
    _(@"Revert to Saved"), @"Revert To Saved",
    _(@"Page Setup..."), @"Page Layout...", nil];
  NSMutableDictionary *items = [NSMutableDictionary dictionary];
  NSMenuItem *showProperties;

  for (NSString *title in [NSArray arrayWithObjects:@"Save To...", @"Reread", nil]) {
    NSInteger idx = [documentMenu indexOfItemWithTitle:title];

    if (idx < 0) {
      [NSException raise:NSInternalInconsistencyException
                  format:@"Edit.gorm no longer has the %@ item", title];
    }
    [documentMenu removeItemAtIndex:idx];
  }

  for (NSMenu *menu in [NSArray arrayWithObjects:documentMenu, formatMenu, appMenu, nil]) {
    for (NSString *title in order) {
      NSInteger idx = [title length] ? [menu indexOfItemWithTitle:title] : -1;

      if (idx >= 0) {
        [items setObject:[menu itemAtIndex:idx] forKey:title];
        [menu removeItemAtIndex:idx];
      }
    }
  }
  showProperties = [[[NSMenuItem alloc] initWithTitle:@"Show Properties"
                                               action:@selector(showProperties:)
                                        keyEquivalent:@"p"] autorelease];
  [showProperties setKeyEquivalentModifierMask:NSCommandKeyMask | NSAlternateKeyMask];
  [items setObject:showProperties forKey:@"Show Properties"];

  for (NSInteger idx = [documentMenu numberOfItems] - 1; idx >= 0; idx--) {
    if ([[documentMenu itemAtIndex:idx] isSeparatorItem]) {
      [documentMenu removeItemAtIndex:idx];
    }
  }

  /* Items this order does not know keep their place after it. */
  NSInteger position = 0;
  for (NSString *title in order) {
    NSMenuItem *item = [items objectForKey:title];

    if ([title length] == 0) {
      [documentMenu insertItem:[NSMenuItem separatorItem] atIndex:position++];
    }
    else if (item != nil) {
      if ([renamed objectForKey:title]) {
        [item setTitle:[renamed objectForKey:title]];
      }
      [documentMenu insertItem:item atIndex:position++];
    }
  }
}

- (NSMenu *) _appMenu
{
  for (NSMenuItem *item in [[NSApp mainMenu] itemArray]) {
    NSMenu *sub = [item submenu];
    if (sub && ([sub indexOfItemWithTitle:@"Hide"] >= 0
                || [sub indexOfItemWithTitle:@"Quit"] >= 0)) {
      return sub;
    }
  }
  return nil;
}

/* Returns the item with the given action from the menu or one of its
 * submenus, or nil. Like RequiredItem, the item outlives its removal. */
static NSMenuItem *ItemWithAction(NSMenu *menu, SEL action)
{
  for (NSMenuItem *item in [menu itemArray]) {
    if ([item action] != NULL && sel_isEqual([item action], action)) {
      return [[item retain] autorelease];
    }
    if ([item submenu] != nil) {
      NSMenuItem *found = ItemWithAction([item submenu], action);
      if (found != nil) {
        return found;
      }
    }
  }
  return nil;
}

/* The interface file keeps About and Preferences in an Info submenu and
 * has a Scripts item that needs StepTalk, so the application menu is
 * rebuilt in the expected order: About | Preferences | Services | Hide,
 * Hide Others, Show All | Quit. Help has no help book to show and is
 * left out. */
- (void) _arrangeAppMenu
{
  NSMenu *menu = [self _appMenu];
  NSMenuItem *about = ItemWithAction(menu, @selector(showInfoPanel:));
  NSMenuItem *prefs = ItemWithAction(menu, @selector(showPanel:));
  NSMenuItem *services = (NSMenuItem *)[menu itemWithTitle:@"Services"];
  NSMenuItem *hide = ItemWithAction(menu, @selector(hide:));
  NSMenuItem *quit = ItemWithAction(menu, @selector(terminate:));
  NSMenuItem *hideOthers;
  NSMenuItem *showAll;
  NSArray *items;

  if (about == nil || prefs == nil || services == nil || hide == nil
      || quit == nil) {
    [NSException raise:NSInternalInconsistencyException
                format:@"The application menu lacks a standard item"];
  }
  items = [NSArray arrayWithObjects:about, prefs, services, hide, quit, nil];
  for (NSMenuItem *item in items) {
    [[item menu] removeItem:[[item retain] autorelease]];
  }
  [menu removeAllItems];

  /* The standard panel shows the icon, name, release, authors and
   * copyright from the Info.plist, like the other applications. */
  [about setTitle:_(@"About TextEdit")];
  [about setTarget:nil];
  [about setAction:@selector(orderFrontStandardAboutPanel:)];
  [prefs setKeyEquivalent:@","];
  [prefs setKeyEquivalentModifierMask:NSCommandKeyMask];
  [hide setTitle:_(@"Hide TextEdit")];
  [quit setTitle:_(@"Quit TextEdit")];
  hideOthers = [[[NSMenuItem alloc] initWithTitle:_(@"Hide Others")
                                           action:@selector(hideOtherApplications:)
                                    keyEquivalent:@"h"] autorelease];
  [hideOthers setKeyEquivalentModifierMask:NSCommandKeyMask | NSAlternateKeyMask];
  showAll = [[[NSMenuItem alloc] initWithTitle:_(@"Show All")
                                        action:@selector(unhideAllApplications:)
                                 keyEquivalent:@""] autorelease];

  [menu addItem:about];
  [menu addItem:[NSMenuItem separatorItem]];
  [menu addItem:prefs];
  [menu addItem:[NSMenuItem separatorItem]];
  [menu addItem:services];
  [menu addItem:[NSMenuItem separatorItem]];
  [menu addItem:hide];
  [menu addItem:hideOthers];
  [menu addItem:showAll];
  [menu addItem:[NSMenuItem separatorItem]];
  [menu addItem:quit];
}

/* The interface file has Allow Hyphenation, but GNUstep's layout manager
 * does not hyphenate, so the item could never do anything. */
- (void) _removeHyphenationMenuItem
{
  NSMenuItem *item = ItemWithAction([NSApp mainMenu], @selector(toggleHyphenation:));

  if (item == nil) {
    [NSException raise:NSInternalInconsistencyException
                format:@"The Format menu lacks Allow Hyphenation"];
  }
  [[item menu] removeItem:item];
}

/* Returns the item with the given title in the menu, which the
 * interface file is expected to have. The item outlives its removal
 * from the menu, so it can be moved to another one. */
static NSMenuItem *RequiredItem(NSMenu *menu, NSString *title)
{
  NSMenuItem *item = (NSMenuItem *)[menu itemWithTitle:title];

  if (item == nil) {
    [NSException raise:NSInternalInconsistencyException
                format:@"The menu %@ lacks %@", [menu title], title];
  }
  return [[item retain] autorelease];
}

/* Empties the menu and fills it with the items in order; an NSNull
 * stands for a separator. The array keeps the items alive meanwhile. */
static void FillMenu(NSMenu *menu, NSArray *items)
{
  [menu removeAllItems];
  for (id item in items) {
    [menu addItem:(item == [NSNull null] ? [NSMenuItem separatorItem] : item)];
  }
}

static void SetKey(NSMenuItem *item, NSString *key, NSUInteger modifiers)
{
  [item setKeyEquivalent:key];
  [item setKeyEquivalentModifierMask:modifiers];
}

/* The interface file has the NeXT names and order. The Format menu gets
 * the familiar ones: Show Fonts, Bigger, Show Colors, Copy Style, a
 * Justify item, groups, and Command-R for the ruler, which moves Make
 * Rich Text to Shift-Command-T. */
- (void) _arrangeFormatMenu
{
  NSMenu *format = [[[NSApp mainMenu] itemWithTitle:@"Format"] submenu];
  NSMenu *font = [RequiredItem(format, @"Font") submenu];
  NSMenu *text = [RequiredItem(format, @"Text") submenu];
  NSMenuItem *showFonts = RequiredItem(font, @"Font Panel...");
  NSMenuItem *bold = RequiredItem(font, @"Bold");
  NSMenuItem *italic = RequiredItem(font, @"Italic");
  NSMenuItem *underline = RequiredItem(font, @"Underline");
  NSMenuItem *kern = RequiredItem(font, @"Kern");
  NSMenuItem *ligature = RequiredItem(font, @"Ligature");
  NSMenuItem *baseline = RequiredItem(font, @"Baseline");
  NSMenuItem *colors = RequiredItem(font, @"Colors...");
  NSMenuItem *bigger = RequiredItem(font, @"Larger");
  NSMenuItem *smaller = RequiredItem(font, @"Smaller");
  NSMenuItem *copyStyle = RequiredItem(font, @"Copy Font");
  NSMenuItem *pasteStyle = RequiredItem(font, @"Paste Font");
  NSMenuItem *alignLeft = RequiredItem(text, @"Align Left");
  NSMenuItem *center = RequiredItem(text, @"Center");
  NSMenuItem *alignRight = RequiredItem(text, @"Align Right");
  NSMenuItem *ruler = RequiredItem(text, @"Show Ruler");
  NSMenuItem *copyRuler = RequiredItem(text, @"Copy Ruler");
  NSMenuItem *pasteRuler = RequiredItem(text, @"Paste Ruler");
  NSMenuItem *justify;

  [showFonts setTitle:_(@"Show Fonts")];
  [colors setTitle:_(@"Show Colors")];
  SetKey(colors, @"C", NSCommandKeyMask);
  [bigger setTitle:_(@"Bigger")];
  [copyStyle setTitle:_(@"Copy Style")];
  SetKey(copyStyle, @"c", NSCommandKeyMask | NSAlternateKeyMask);
  [pasteStyle setTitle:_(@"Paste Style")];
  SetKey(pasteStyle, @"v", NSCommandKeyMask | NSAlternateKeyMask);
  FillMenu(font, [NSArray arrayWithObjects:
    showFonts, bold, italic, underline, [NSNull null],
    bigger, smaller, [NSNull null],
    kern, ligature, baseline, [NSNull null],
    colors, [NSNull null],
    copyStyle, pasteStyle, nil]);

  justify = [[[NSMenuItem alloc] initWithTitle:_(@"Justify")
                                        action:@selector(alignJustified:)
                                 keyEquivalent:@""] autorelease];
  SetKey(ruler, @"r", NSCommandKeyMask);
  SetKey(copyRuler, @"c", NSCommandKeyMask | NSControlKeyMask);
  SetKey(pasteRuler, @"v", NSCommandKeyMask | NSControlKeyMask);
  FillMenu(text, [NSArray arrayWithObjects:
    alignLeft, center, justify, alignRight, [NSNull null],
    ruler, copyRuler, pasteRuler, nil]);

  NSMenuItem *rich = ItemWithAction(format, @selector(toggleRich:));
  NSMenuItem *preventEditing;

  if (rich == nil) {
    [NSException raise:NSInternalInconsistencyException
                format:@"The Format menu lacks Make Plain Text"];
  }
  SetKey(rich, @"T", NSCommandKeyMask);
  SetKey(ItemWithAction(format, @selector(togglePageBreaks:)), @"W", NSCommandKeyMask);
  preventEditing = [[[NSMenuItem alloc] initWithTitle:_(@"Prevent Editing")
                                               action:@selector(toggleReadOnly:)
                                        keyEquivalent:@""] autorelease];
  [format insertItem:preventEditing atIndex:[format indexOfItem:rich] + 1];
}

/* The other applications on the desktop have a Window menu with
 * Minimize, Zoom | Bring All to Front, so TextEdit's NeXT style Windows
 * menu becomes the same. It is arranged before any window is listed. */
- (void) _arrangeWindowMenu
{
  NSMenuItem *windowItem = RequiredItem([NSApp mainMenu], @"Windows");
  NSMenu *menu = [windowItem submenu];
  NSMenuItem *minimize = ItemWithAction(menu, @selector(performMiniaturize:));
  NSMenuItem *bringAll = ItemWithAction(menu, @selector(arrangeInFront:));
  NSMenuItem *zoom;

  if (minimize == nil || bringAll == nil) {
    [NSException raise:NSInternalInconsistencyException
                format:@"The Windows menu lacks a standard item"];
  }
  [windowItem setTitle:_(@"Window")];
  [menu setTitle:_(@"Window")];
  [minimize setTitle:_(@"Minimize")];
  [bringAll setTitle:_(@"Bring All to Front")];
  zoom = [[[NSMenuItem alloc] initWithTitle:_(@"Zoom")
                                     action:@selector(performZoom:)
                              keyEquivalent:@""] autorelease];
  FillMenu(menu, [NSArray arrayWithObjects:
    minimize, zoom, [NSNull null], bringAll, [NSNull null], nil]);
}

/* The interface file lists the spelling items loose and Select All
 * apart. The Edit menu gets the expected groups: Undo, Redo | Cut, Copy,
 * Paste, Delete, Select All | Add Link..., Attach Files... | Find |
 * Spelling, a submenu that also offers checking while typing. */
- (void) _arrangeEditMenu
{
  NSMenu *edit = [RequiredItem([NSApp mainMenu], @"Edit") submenu];
  NSMenuItem *undo = RequiredItem(edit, @"Undo");
  NSMenuItem *redo = RequiredItem(edit, @"Redo");
  NSMenuItem *cut = RequiredItem(edit, @"Cut");
  NSMenuItem *copy = RequiredItem(edit, @"Copy");
  NSMenuItem *paste = RequiredItem(edit, @"Paste");
  NSMenuItem *delete = RequiredItem(edit, @"Delete");
  NSMenuItem *selectAll = RequiredItem(edit, @"Select All");
  NSMenuItem *addLink = RequiredItem(edit, @"Add Link...");
  NSMenuItem *attach = RequiredItem(edit, @"Attach Files...");
  NSMenuItem *find = RequiredItem(edit, @"Find");
  NSMenuItem *showSpelling = RequiredItem(edit, @"Spelling...");
  NSMenuItem *checkSpelling = RequiredItem(edit, @"Check Spelling");
  NSMenu *spelling = [[[NSMenu alloc] initWithTitle:_(@"Spelling")] autorelease];
  NSMenuItem *spellingItem;
  NSMenuItem *asYouType;

  SetKey(attach, @"A", NSCommandKeyMask);
  asYouType = [[[NSMenuItem alloc] initWithTitle:_(@"Check Spelling as You Type")
                                          action:@selector(toggleContinuousSpellChecking:)
                                   keyEquivalent:@""] autorelease];
  spellingItem = [[[NSMenuItem alloc] initWithTitle:_(@"Spelling")
                                             action:@selector(submenuAction:)
                                      keyEquivalent:@""] autorelease];

  FillMenu(edit, [NSArray arrayWithObjects:
    undo, redo, [NSNull null],
    cut, copy, paste, delete, selectAll, [NSNull null],
    addLink, attach, [NSNull null],
    find, spellingItem, nil]);
  FillMenu(spelling, [NSArray arrayWithObjects:
    showSpelling, checkSpelling, asYouType, nil]);
  [edit setSubmenu:spelling forItem:spellingItem];
  [spellingItem setTarget:edit];
  [spellingItem setAction:@selector(submenuAction:)];
}

- (void) _addMenuSeparators
{
  NSMenu *mainMenu = [NSApp mainMenu];
  NSMenu *menu;
  NSInteger idx;

  // Format: Font | --- | Text | --- | Styles | --- | toggle items
  menu = [[mainMenu itemWithTitle:@"Format"] submenu];
  if (menu) {
    idx = [menu indexOfItemWithTitle:@"Styles"];
    if (idx >= 0) [menu insertItem:[NSMenuItem separatorItem] atIndex:idx + 1];
    idx = [menu indexOfItemWithTitle:@"Text"];
    if (idx >= 0) [menu insertItem:[NSMenuItem separatorItem] atIndex:idx + 1];
    idx = [menu indexOfItemWithTitle:@"Font"];
    if (idx >= 0) [menu insertItem:[NSMenuItem separatorItem] atIndex:idx + 1];
  }
}

- (void) showProperties:(id)sender
{
  [[PropertiesPanel sharedInstance] showProperties:sender];
}

- (void) undo:(id)sender
{
  Document *doc = [Document documentForWindow: [NSApp keyWindow]];
  [doc undo: sender];
}

- (void) redo:(id)sender
{
  Document *doc = [Document documentForWindow: [NSApp keyWindow]];
  [doc redo: sender];
}

- (BOOL) validateMenuItem:(NSMenuItem *)aCell
{
  SEL action = [aCell action];

  if (sel_isEqual(action, @selector(undo:)) || sel_isEqual(action, @selector(redo:)))
    {
      NSUndoManager *undo = [[Document documentForWindow:[NSApp keyWindow]] undoManager];
      BOOL isUndo = sel_isEqual(action, @selector(undo:));

      /* With no document there is nothing to name. */
      if (undo == nil)
        {
          [aCell setTitle:(isUndo ? _(@"Undo") : _(@"Redo"))];
          return NO;
        }
      [aCell setTitle:(isUndo ? [undo undoMenuItemTitle] : [undo redoMenuItemTitle])];
      return isUndo ? [undo canUndo] : [undo canRedo];
    }
  return YES;
}

- (NSArray*) documents
{
  NSMutableArray* ls = [NSMutableArray array];
  for (NSWindow* win in [NSApp windows]) {
    if ([[win delegate] isKindOfClass: [Document class]]) {
      [ls addObject:[win delegate]];
    }
  }
  return ls;
}

- (Document*) currentDocument 
{
  return [[self documents] firstObject];
}

@end

/*
 1/28/95 aozer	Created for Edit II.
 7/21/95 aozer	Command line file names2
*/
