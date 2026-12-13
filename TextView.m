#import "TextView.h"
#import "Localization.h"
#import "MultiplePageView.h"
#import <objc/runtime.h>

@implementation TextView

- (void) drawPageBorderWithSize:(NSSize)size
{
  DrawPrintHeaderAndFooter(size);
}

/* GNUstep's text view records its changes for undo without a name, so
 * Edit > Undo never says what it undoes. Each change is named after the
 * action that makes it, and keyboard edits are Typing. */
- (BOOL) shouldChangeTextInRange:(NSRange)range replacementString:(NSString *)string
{
  BOOL result = [super shouldChangeTextInRange:range replacementString:string];
  NSUndoManager *undo = [self undoManager];
  NSString *name = undoActionName;
  NSEvent *event = [NSApp currentEvent];

  /* A key with Command is a menu shortcut, not typing. */
  if (name == nil && [event type] == NSKeyDown
      && ([event modifierFlags] & NSCommandKeyMask) == 0) {
    name = _(@"Typing");
  }
  /* Undoing and redoing keep the name of the change they reverse. */
  if (result && [self allowsUndo] && name != nil
      && ![undo isUndoing] && ![undo isRedoing]) {
    [undo setActionName:name];
  }
  return result;
}

/* Plain text has one font and no paragraph formatting, so the commands
 * that format part of the text or show the ruler are off there. */
static BOOL IsRichTextOnly(SEL action)
{
  return sel_isEqual(action, @selector(toggleRuler:))
    || sel_isEqual(action, @selector(copyRuler:))
    || sel_isEqual(action, @selector(pasteRuler:))
    || sel_isEqual(action, @selector(alignLeft:))
    || sel_isEqual(action, @selector(alignCenter:))
    || sel_isEqual(action, @selector(alignRight:))
    || sel_isEqual(action, @selector(alignJustified:))
    || sel_isEqual(action, @selector(underline:))
    || sel_isEqual(action, @selector(pasteFont:))
    || sel_isEqual(action, @selector(orderFrontLinkPanel:))
    || sel_isEqual(action, @selector(orderFrontStylesPanel:))
    || sel_isEqual(action, @selector(performStylesPanelAction:));
}

/* The commands of TextEdit's own that change the text; NSTextView turns
 * off its own ones in a text that cannot be edited. */
static BOOL ChangesText(SEL action)
{
  return sel_isEqual(action, @selector(pasteRuler:))
    || sel_isEqual(action, @selector(alignLeft:))
    || sel_isEqual(action, @selector(alignCenter:))
    || sel_isEqual(action, @selector(alignRight:))
    || sel_isEqual(action, @selector(alignJustified:))
    || sel_isEqual(action, @selector(underline:))
    || sel_isEqual(action, @selector(pasteFont:))
    || sel_isEqual(action, @selector(orderFrontLinkPanel:))
    || sel_isEqual(action, @selector(performStylesPanelAction:));
}

- (BOOL) validateUserInterfaceItem:(id<NSValidatedUserInterfaceItem>)item
{
  if (![self isRichText] && IsRichTextOnly([item action])) {
    return NO;
  }
  if (![self isEditable] && ChangesText([item action])) {
    return NO;
  }
  return [super validateUserInterfaceItem:item];
}

/* Runs NSTextView's implementation of the action with the undo name set
 * for the changes it makes. An action run by another one, like delete:
 * by cut:, keeps the name of the one the user chose. */
- (void) _perform:(SEL)action sender:(id)sender undoName:(NSString *)name
{
  NSString *outer = undoActionName;
  IMP imp = class_getMethodImplementation([NSTextView class], action);

  undoActionName = (outer != nil) ? outer : name;
  ((void (*)(id, SEL, id))imp)(self, action, sender);
  undoActionName = outer;
}

- (void) cut:(id)sender
{
  [self _perform:_cmd sender:sender undoName:_(@"Cut")];
}

- (void) paste:(id)sender
{
  [self _perform:_cmd sender:sender undoName:_(@"Paste")];
}

- (void) pasteAsPlainText:(id)sender
{
  [self _perform:_cmd sender:sender undoName:_(@"Paste")];
}

- (void) pasteAsRichText:(id)sender
{
  [self _perform:_cmd sender:sender undoName:_(@"Paste")];
}

- (void) delete:(id)sender
{
  [self _perform:_cmd sender:sender undoName:_(@"Delete")];
}

- (void) changeFont:(id)sender
{
  [self _perform:_cmd sender:sender undoName:_(@"Set Font")];
}

- (void) underline:(id)sender
{
  [self _perform:_cmd sender:sender undoName:_(@"Underline")];
}

- (void) changeColor:(id)sender
{
  [self _perform:_cmd sender:sender undoName:_(@"Set Color")];
}

- (void) alignLeft:(id)sender
{
  [self _perform:_cmd sender:sender undoName:_(@"Set Alignment")];
}

- (void) alignCenter:(id)sender
{
  [self _perform:_cmd sender:sender undoName:_(@"Set Alignment")];
}

- (void) alignRight:(id)sender
{
  [self _perform:_cmd sender:sender undoName:_(@"Set Alignment")];
}

- (void) alignJustified:(id)sender
{
  [self _perform:_cmd sender:sender undoName:_(@"Set Alignment")];
}

- (void) pasteFont:(id)sender
{
  [self _perform:_cmd sender:sender undoName:_(@"Paste Style")];
}

- (void) pasteRuler:(id)sender
{
  [self _perform:_cmd sender:sender undoName:_(@"Paste Ruler")];
}

- (void) orderFrontLinkPanel:(id)sender
{
  if (!linkPanel) {
    if (![NSBundle loadNibNamed:@"LinkPanel" owner:self]) {
      [NSException raise:NSInternalInconsistencyException
                  format:@"LinkPanel.gorm could not be loaded"];
    }
    LocalizeWindow(linkPanel);
    FitWindowToText(linkPanel);
  }
  NSRange r = {0, 0};

  NSRange s = [self selectedRange];
  NSDictionary* dict = [[self textStorage]attributesAtIndex:s.location effectiveRange:&r];
  NSURL* url = [dict objectForKey:NSLinkAttributeName];

  if (url) {
    if (s.length == 0 && r.length > 0) {
      [self setSelectedRange:r];
    }
    [linkField setStringValue:[url description]];
  }

  [linkPanel makeKeyAndOrderFront:sender];
}

- (void) peformLinkPanelAction:(id)sender
{
  NSString *outer = undoActionName;

  undoActionName = _(@"Set Link");
  [self _peformLinkPanelAction:sender];
  undoActionName = outer;
}

- (void) _peformLinkPanelAction:(id)sender
{
  NSRange selectionRange = [self selectedRange];
  if ([self shouldChangeTextInRange:selectionRange replacementString:nil]) {
    if ([sender tag] == 1) {
      NSURL* url = [NSURL URLWithString:[linkField stringValue]];
      if (url) {
        NSMutableDictionary* dict = [NSMutableDictionary new];
        [dict setObject:url forKey:NSLinkAttributeName];

        [[self textStorage] setAttributes:dict range:selectionRange];
        [dict release];
      }
    }
    else {
      NSDictionary* dict = [NSDictionary new];
      [[self textStorage] setAttributes:dict range:selectionRange];
      [dict release];
    }
    [self didChangeText];
  }

  [linkPanel orderOut:self];
}

- (void) orderFrontStylesPanel:(id)sender
{
  [[StylesPanel sharedInstance] orderFrontStylesPanel: sender];
}

- (void) performStylesPanelAction:(id)sender
{
  NSString *outer = undoActionName;

  undoActionName = _(@"Set Style");
  [self _performStylesPanelAction:sender];
  undoActionName = outer;
}

- (void) _performStylesPanelAction:(id)sender
{
  NSRange s = [self selectedRange];
  NSRange r = {0, 0};
  if ([sender tag] == 10 && s.length > 0) { /* set style from the selection */
    NSDictionary* dict = [[self textStorage]attributesAtIndex:s.location effectiveRange:&r];
    [[StylesPanel sharedInstance] setSelectedStyle: dict];
  }
  else if ([sender tag] == 30) { /* clear styles */
    NSDictionary* dict = [NSDictionary dictionary];
    if (dict && s.length > 0) {
      if ([self shouldChangeTextInRange:s replacementString:nil]) {
        [[self textStorage] setAttributes:dict range:s];
        [self didChangeText];
      }
    }
    else if (dict) {
      [self setTypingAttributes:dict];
    }
  }
  else { /* apply styles */
    NSDictionary* dict = [[StylesPanel sharedInstance] selectedStyle];
    if (dict && s.length > 0) {
      if ([self shouldChangeTextInRange:s replacementString:nil]) {
        [[self textStorage] setAttributes:dict range:s];
        [self didChangeText];
      }
    }
    else if (dict) {
      [self setTypingAttributes:dict];
    }
  }
}

- (void) changeFontSize:(id)sender
{
  NSString *outer = undoActionName;

  undoActionName = _(@"Set Font");
  [self _changeFontSize:sender];
  undoActionName = outer;
}

- (void) _changeFontSize:(id)sender
{
  NSRange s = [self selectedRange];
  NSRange r = {0, 0};

  if (s.length == 0) return;

  NSDictionary* dict = [[self textStorage]attributesAtIndex:s.location effectiveRange:&r];
  NSFont* font = [dict valueForKey:@"NSFont"];
 
  if (([sender tag] < 0 && [font pointSize] > 5) || [sender tag] > 0) {
    font = [[NSFontManager sharedFontManager] convertFont:font 
                                                   toSize:[font pointSize] + [sender tag]];

    dict = [dict mutableCopy];
    [dict setValue:font forKey:@"NSFont"];
    if ([self shouldChangeTextInRange:s replacementString:nil]) {
      [[self textStorage] setAttributes:dict range:s];
      [self didChangeText];
    }
  }
}

@end
