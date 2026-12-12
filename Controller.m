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
#import "StylesPanel.h"

@interface Controller ()
- (NSArray *) _editedDocuments;
- (void) _reviewNextEditedDocument;
- (void) _enableOpenRecentMenu;
- (void) _moveCloseToDocumentMenu;
- (NSMenu *) _appMenu;
- (void) _addMenuSeparators;
@end

@implementation Controller

- (void)applicationDidFinishLaunching:(NSNotification *)note
{
  if ([NSApp isScriptingSupported]) {
    [NSApp initializeApplicationScripting];
  }

  [[StylesPanel sharedInstance] setStylesMenu:[stylesMenu submenu]];

  NSArray *args = [[NSProcessInfo processInfo] arguments];

  // If no file was passed, create untitled document
  if ([args count] <= 1) {
    [Document openUntitled];
  }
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
    [Preferences saveDefaults];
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
      [Preferences saveDefaults];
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
    [Preferences saveDefaults];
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
  return [Document openDocumentWithPath: filename encoding: UnknownStringEncoding];
}

/*
  This is like -application:openFile:, except the method deletes the
  file once it has been opened.
*/
- (BOOL) application:(NSApplication *)sender openTempFile:(NSString *)filename
{
  NSFileManager	*fm = [NSFileManager defaultManager];
  Document		*document;
  BOOL			tmp = [Document openDocumentWithPath: filename encoding: UnknownStringEncoding];

  document = [Document documentForPath: filename];
  if (document) {
    [document setDocumentEdited: YES];
    [document setDocumentName: nil];
    [fm removeFileAtPath: filename handler: nil];
  }
  return tmp;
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
    document =	[[Document alloc] initWithPath: filename encoding: UnknownStringEncoding];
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

/*** Info Panel related stuff ***/

- (void) showInfoPanel:(id)sender
{
  if (!infoPanel)
    {
      if (![NSBundle loadNibNamed:@"Info" owner:self])
        {
          NSLog (@"Failed to load Info.nib");
          NSBeep ();
          return;
        }
      [infoPanel center];
    }
  [infoPanel makeKeyAndOrderFront:nil];
}

- (void) setVersionField:(id)versionField
{
  const char *TextEdit_VERS_NUM = "40";

  if (strlen (TextEdit_VERS_NUM) > 0)
    {
      NSString *versionString = [NSString stringWithFormat:NSLocalizedString (@"Release 4 (v%s)", @"Version string.  %s is replaced by the version number."), TextEdit_VERS_NUM];

      [versionField setStringValue:versionString];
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
  [self _addMenuSeparators];
}



  [[StylesPanel sharedInstance] setStylesMenu:[stylesMenu submenu]];

  NSArray *args = [[NSProcessInfo processInfo] arguments];

  // If no file was passed, create untitled document
  if ([args count] <= 1) {
    [Document openUntitled];
  }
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
    [Preferences saveDefaults];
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
      [Preferences saveDefaults];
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
    [Preferences saveDefaults];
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
  return [Document openDocumentWithPath: filename encoding: UnknownStringEncoding];
}

/*
  This is like -application:openFile:, except the method deletes the
  file once it has been opened.
*/
- (BOOL) application:(NSApplication *)sender openTempFile:(NSString *)filename
{
  NSFileManager	*fm = [NSFileManager defaultManager];
  Document		*document;
  BOOL			tmp = [Document openDocumentWithPath: filename encoding: UnknownStringEncoding];

  document = [Document documentForPath: filename];
  if (document) {
    [document setDocumentEdited: YES];
    [document setDocumentName: nil];
    [fm removeFileAtPath: filename handler: nil];
  }
  return tmp;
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
    document =	[[Document alloc] initWithPath: filename encoding: UnknownStringEncoding];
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

/*** Info Panel related stuff ***/

- (void) showInfoPanel:(id)sender
{
  if (!infoPanel)
    {
      if (![NSBundle loadNibNamed:@"Info" owner:self])
        {
          NSLog (@"Failed to load Info.nib");
          NSBeep ();
          return;
        }
      [infoPanel center];
    }
  [infoPanel makeKeyAndOrderFront:nil];
}

- (void) setVersionField:(id)versionField
{
  const char *TextEdit_VERS_NUM = "40";

  if (strlen (TextEdit_VERS_NUM) > 0)
    {
      NSString *versionString = [NSString stringWithFormat:NSLocalizedString (@"Release 4 (v%s)", @"Version string.  %s is replaced by the version number."), TextEdit_VERS_NUM];

      [versionField setStringValue:versionString];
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
  [self _addMenuSeparators];
}

/* The interface file stores Open Recent without the action that opens a
 * submenu, and the menu disables an item that has no action. Attaching
 * the submenu again gives the item that action. */
- (void) _enableOpenRecentMenu
{
  NSMenu *documentMenu = [[[NSApp mainMenu] itemWithTitle:@"Document"] submenu];
  NSMenuItem *recentItem = (NSMenuItem *)[documentMenu itemWithTitle:@"Open Recent"];

  [documentMenu setSubmenu:[recentItem submenu] forItem:recentItem];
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

- (void) _addMenuSeparators
{
  NSMenu *mainMenu = [NSApp mainMenu];
  NSMenu *menu;
  NSInteger idx;

  // Application menu: Info Panel... | --- | Preferences... | --- | Help... | --- | Hide | --- | Quit
  menu = [self _appMenu];
  if (menu) {
    idx = [menu indexOfItemWithTitle:@"Quit"];
    if (idx >= 0) [menu insertItem:[NSMenuItem separatorItem] atIndex:idx];
    idx = [menu indexOfItemWithTitle:@"Hide"];
    if (idx >= 0) [menu insertItem:[NSMenuItem separatorItem] atIndex:idx];
    idx = [menu indexOfItemWithTitle:@"Help..."];
    if (idx >= 0) [menu insertItem:[NSMenuItem separatorItem] atIndex:idx];
    idx = [menu indexOfItemWithTitle:@"Preferences..."];
    if (idx >= 0) [menu insertItem:[NSMenuItem separatorItem] atIndex:idx + 1];
    idx = [menu indexOfItemWithTitle:@"Info Panel..."];
    if (idx >= 0) [menu insertItem:[NSMenuItem separatorItem] atIndex:idx + 1];
  }

  // Document: New, Open..., Open Recent | --- | Save..., Save As..., Save To..., Save All | --- | Reread, Revert To Saved | --- | Close
  menu = [[mainMenu itemWithTitle:@"Document"] submenu];
  if (menu) {
    idx = [menu indexOfItemWithTitle:@"Revert To Saved"];
    if (idx >= 0) [menu insertItem:[NSMenuItem separatorItem] atIndex:idx + 1];
    idx = [menu indexOfItemWithTitle:@"Save All"];
    if (idx >= 0) [menu insertItem:[NSMenuItem separatorItem] atIndex:idx + 1];
    idx = [menu indexOfItemWithTitle:@"Open Recent"];
    if (idx >= 0) [menu insertItem:[NSMenuItem separatorItem] atIndex:idx + 1];
  }

  // Edit: Cut, Copy, Paste, Delete | --- | Find | --- | Attach Files..., Add Link..., Spelling... | --- | Select All
  menu = [[mainMenu itemWithTitle:@"Edit"] submenu];
  if (menu) {
    idx = [menu indexOfItemWithTitle:@"Select All"];
    if (idx >= 0) [menu insertItem:[NSMenuItem separatorItem] atIndex:idx];
    idx = [menu indexOfItemWithTitle:@"Spelling..."];
    if (idx >= 0) [menu insertItem:[NSMenuItem separatorItem] atIndex:idx + 1];
    idx = [menu indexOfItemWithTitle:@"Find"];
    if (idx >= 0) [menu insertItem:[NSMenuItem separatorItem] atIndex:idx + 1];
    idx = [menu indexOfItemWithTitle:@"Delete"];
    if (idx >= 0) [menu insertItem:[NSMenuItem separatorItem] atIndex:idx + 1];
  }

  // Format: Font | --- | Text | --- | Styles | --- | toggle items | --- | Page Layout...
  menu = [[mainMenu itemWithTitle:@"Format"] submenu];
  if (menu) {
    idx = [menu indexOfItemWithTitle:@"Page Layout..."];
    if (idx >= 0) [menu insertItem:[NSMenuItem separatorItem] atIndex:idx];
    idx = [menu indexOfItemWithTitle:@"Styles"];
    if (idx >= 0) [menu insertItem:[NSMenuItem separatorItem] atIndex:idx + 1];
    idx = [menu indexOfItemWithTitle:@"Text"];
    if (idx >= 0) [menu insertItem:[NSMenuItem separatorItem] atIndex:idx + 1];
    idx = [menu indexOfItemWithTitle:@"Font"];
    if (idx >= 0) [menu insertItem:[NSMenuItem separatorItem] atIndex:idx + 1];
  }

  // Windows: Arrange in Front | --- | Miniaturize Window | --- | Print...
  menu = [[mainMenu itemWithTitle:@"Windows"] submenu];
  if (menu) {
    idx = [menu indexOfItemWithTitle:@"Print..."];
    if (idx >= 0) [menu insertItem:[NSMenuItem separatorItem] atIndex:idx];
    idx = [menu indexOfItemWithTitle:@"Miniaturize Window"];
    if (idx >= 0) [menu insertItem:[NSMenuItem separatorItem] atIndex:idx + 1];
    idx = [menu indexOfItemWithTitle:@"Arrange in Front"];
    if (idx >= 0) [menu insertItem:[NSMenuItem separatorItem] atIndex:idx + 1];
  }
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

  if (action == @selector(undo:) || action == @selector(redo:))
    {
      Document *doc = [Document documentForWindow: [NSApp keyWindow]];
      if (action == @selector(undo:))
        {
          [aCell setTitle:[[doc undoManager] undoMenuItemTitle]];
          return doc && [[doc undoManager] canUndo];
        }
      else
        {
          [aCell setTitle:[[doc undoManager] redoMenuItemTitle]];
          return doc && [[doc undoManager] canRedo];
        }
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
