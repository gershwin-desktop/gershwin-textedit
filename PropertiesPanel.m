#import "PropertiesPanel.h"
#import "Document.h"
#import "Localization.h"

static const CGFloat Margin = 20.0;
static const CGFloat LabelGap = 8.0;
static const CGFloat RowGap = 8.0;
static const CGFloat FieldWidth = 260.0;
static const CGFloat FieldHeight = 22.0;
static const CGFloat CommentHeight = 66.0;

static PropertiesPanel *sharedInstance = nil;

NSString *PropertyFieldText(id value)
{
  if ([value isKindOfClass:[NSArray class]]) {
    return [value componentsJoinedByString:@", "];
  }
  if (value == nil) {
    return @"";
  }
  return value;
}

id PropertyValueForFieldText(NSString *key, NSString *text)
{
  NSCharacterSet *space = [NSCharacterSet whitespaceAndNewlineCharacterSet];

  if ([key isEqualToString:NSKeywordsDocumentAttribute]) {
    NSMutableArray *keywords = [NSMutableArray array];

    for (NSString *keyword in [text componentsSeparatedByString:@","]) {
      keyword = [keyword stringByTrimmingCharactersInSet:space];
      if ([keyword length] > 0) {
        [keywords addObject:keyword];
      }
    }
    return ([keywords count] > 0) ? keywords : nil;
  }
  if ([[text stringByTrimmingCharactersInSet:space] length] == 0) {
    return nil;
  }
  /* The text of a field editor changes as it goes on to other fields. */
  return [NSString stringWithString:text];
}

/* Flipped, so rows are laid out from the top. */
@interface PropertiesView : NSView
@end

@implementation PropertiesView
- (BOOL) isFlipped
{
  return YES;
}
@end

@interface PropertiesPanel (Private)
- (Document *) _document;
- (void) _refresh: (NSNotification *)notification;
@end

@implementation PropertiesPanel

+ (PropertiesPanel *) sharedInstance
{
  if (sharedInstance == nil) {
    sharedInstance = [[self alloc] init];
  }
  return sharedInstance;
}

- (id) init
{
  NSArray *titles = [NSArray arrayWithObjects:
    _(@"Author:"), _(@"Company:"), _(@"Copyright:"), _(@"Title:"),
    _(@"Subject:"), _(@"Keywords:"), _(@"Comment:"), nil];
  NSMutableArray *labelViews = [NSMutableArray array];
  NSMutableArray *fieldViews = [NSMutableArray array];
  NSView *content;
  CGFloat labelWidth = 0.0;
  CGFloat y = Margin;
  NSUInteger i;

  if (!(self = [super init])) {
    return nil;
  }
  keys = [DocumentInfoKeys() retain];
  if ([keys count] != [titles count]) {
    [NSException raise:NSInternalInconsistencyException
                format:@"The Properties panel has a label for each attribute"];
  }

  for (NSString *text in titles) {
    NSTextField *label = [[[NSTextField alloc] initWithFrame:NSZeroRect] autorelease];

    [label setStringValue:text];
    [label setEditable:NO];
    [label setSelectable:NO];
    [label setBezeled:NO];
    [label setDrawsBackground:NO];
    [label setAlignment:NSRightTextAlignment];
    [label sizeToFit];
    labelWidth = MAX(labelWidth, NSWidth([label frame]));
    [labelViews addObject:label];
  }

  content = [[[PropertiesView alloc] initWithFrame:NSZeroRect] autorelease];
  for (i = 0; i < [keys count]; i++) {
    NSTextField *label = [labelViews objectAtIndex:i];
    BOOL isComment = [[keys objectAtIndex:i] isEqualToString:NSCommentDocumentAttribute];
    CGFloat height = isComment ? CommentHeight : FieldHeight;
    NSTextField *field = [[[NSTextField alloc] initWithFrame:
      NSMakeRect(Margin + labelWidth + LabelGap, y, FieldWidth, height)] autorelease];

    [field setDelegate:self];
    [field setEditable:YES];
    [[field cell] setScrollable:!isComment];
    [[field cell] setWraps:isComment];
    [label setFrame:NSMakeRect(Margin, y + (FieldHeight - NSHeight([label frame])) / 2.0,
                               labelWidth, NSHeight([label frame]))];
    [content addSubview:label];
    [content addSubview:field];
    [fieldViews addObject:field];
    y += height + RowGap;
  }
  fields = [fieldViews copy];
  labels = [labelViews copy];
  for (i = 0; i < [fields count]; i++) {
    [[fields objectAtIndex:i] setNextKeyView:
      [fields objectAtIndex:(i + 1) % [fields count]]];
  }
  [content setFrameSize:NSMakeSize(Margin + labelWidth + LabelGap + FieldWidth + Margin,
                                   y - RowGap + Margin)];

  panel = [[NSPanel alloc] initWithContentRect:[content frame]
                                     styleMask:(NSTitledWindowMask | NSClosableWindowMask
                                                | NSUtilityWindowMask)
                                       backing:NSBackingStoreBuffered
                                         defer:YES];
  [panel setTitle:_(@"Properties")];
  [panel setContentView:content];
  [panel setInitialFirstResponder:[fields objectAtIndex:0]];
  [panel setFloatingPanel:YES];
  [panel setBecomesKeyOnlyIfNeeded:YES];
  [panel setHidesOnDeactivate:YES];
  [panel setReleasedWhenClosed:NO];
  if (![panel setFrameUsingName:@"Properties"]) {
    [panel center];
  }
  [panel setFrameAutosaveName:@"Properties"];

  /* The panel follows the main window, whose document can change at any
     time, and Revert to Saved changes its properties from outside. */
  [[NSNotificationCenter defaultCenter]
    addObserver:self
       selector:@selector(_refresh:)
           name:NSApplicationDidUpdateNotification
         object:NSApp];
  [self _refresh:nil];
  return self;
}

- (void) showProperties:(id)sender
{
  [self _refresh:nil];
  [panel orderFront:sender];
}

/* A click in the panel leaves the application without a main window for
   a moment; while its window is open, the document shown is still the one
   to edit. */
- (Document *) _document
{
  if ([NSApp mainWindow] != nil) {
    return [Document documentForWindow:[NSApp mainWindow]];
  }
  for (NSWindow *window in [NSApp windows]) {
    if (shownDocument != nil && [window isVisible]
        && [Document documentForWindow:window] == shownDocument) {
      return shownDocument;
    }
  }
  return nil;
}

- (void) _refresh:(NSNotification *)notification
{
  Document *document = [self _document];
  BOOL editable = (document != nil && [document isRichText] && ![document isReadOnly]);
  NSDictionary *info = [document documentInfo];
  NSUInteger i;

  if (document == shownDocument && editable == shownEditable
      && (info == shownInfo || [info isEqualToDictionary:shownInfo])) {
    return;
  }
  /* A field being edited would keep the text of the document shown
     before. */
  if ([[panel firstResponder] isKindOfClass:[NSText class]]) {
    [panel makeFirstResponder:nil];
  }
  shownDocument = document;
  shownEditable = editable;
  [shownInfo release];
  shownInfo = [info copy];
  for (i = 0; i < [keys count]; i++) {
    NSTextField *field = [fields objectAtIndex:i];

    [field setStringValue:PropertyFieldText([info objectForKey:[keys objectAtIndex:i]])];
    [field setEnabled:editable];
    [[labels objectAtIndex:i] setTextColor:(editable ? [NSColor controlTextColor]
                                                     : [NSColor disabledControlTextColor])];
  }
}

/* Each change goes to the document at once, so a save while a field is
   being edited keeps it. */
- (void) controlTextDidChange:(NSNotification *)notification
{
  NSUInteger i = [fields indexOfObjectIdenticalTo:[notification object]];
  Document *document = [self _document];
  NSString *text = [[[notification userInfo] objectForKey:@"NSFieldEditor"] string];
  NSString *key;

  if (i == NSNotFound || document != shownDocument) {
    return;
  }
  key = [keys objectAtIndex:i];
  if (text == nil) {
    text = [[notification object] stringValue];
  }
  [document setDocumentInfoValue:PropertyValueForFieldText(key, text) forKey:key];
  [shownInfo release];
  shownInfo = [[document documentInfo] copy];
}

@end
