#import <AppKit/AppKit.h>
#import "StylesPanel.h"
#import "Localization.h"
#import "Preferences.h"

/* Styles are stored in the defaults as the RTF of one styled character,
 * since attribute dictionaries hold fonts and colors that a property list
 * cannot. */
static NSData* dataForAttributes(NSDictionary* dict) {
  NSAttributedString* str = [[[NSAttributedString alloc] initWithString:@"x" attributes:dict] autorelease];
  return [str RTFFromRange:NSMakeRange(0, 1) documentAttributes:nil];
}

static NSDictionary* attributesForData(NSData* data) {
  NSAttributedString* str = [[[NSAttributedString alloc] initWithRTF:data documentAttributes:NULL] autorelease];
  return [str attributesAtIndex:0 effectiveRange:NULL];
}

#define STYLE_ITEM_TAG 52431

/* Tags of the buttons that send performStylesPanelAction:, as TextView
 * reads them. */
#define SetStyleTag 10
#define ClearStyleTag 30

#define PanelMargin 8.0
#define ButtonGap 6.0

@interface StylesPanel ()
- (void) load;
- (void) save;
- (void) updateStylesMenu;
- (void) _arrangePanel;
- (void) _updateButtons;
@end

static NSButton *ButtonWithAction(NSArray *views, SEL action, NSInteger tag)
{
  for (NSView *view in views) {
    if ([view isKindOfClass:[NSButton class]]
        && sel_isEqual([(NSButton *)view action], action)
        && (tag < 0 || [view tag] == tag)) {
      return (NSButton *)view;
    }
  }
  [NSException raise:NSInternalInconsistencyException
              format:@"StylesPanel.gorm no longer has the %@ button tagged %ld",
              NSStringFromSelector(action), (long)tag];
  return nil;
}

@implementation StylesPanel

- (id )init {
  if (!(self = [super init])) {
    return nil;
  }
  
  styles = [[NSMutableArray alloc] init];

  return self;
}

- (void) awakeFromNib {
  [panel setBecomesKeyOnlyIfNeeded:YES];

  [panel setFrameUsingName:@"styles_panel"];
  [panel setFrameAutosaveName:@"styles_panel"];

  [stylesList setDelegate:self];
  [stylesList setHeaderView:nil];
  [stylesList setBackgroundColor:[NSColor whiteColor]];
  [stylesList setRowHeight:20];

  [self load];

  [stylesList reloadData];
}

static id sharedStylesPanel = nil;

+ (id) sharedInstance {
  if (! sharedStylesPanel) {
    sharedStylesPanel = [[self alloc] init];
    if (![NSBundle loadNibNamed:@"StylesPanel" owner:sharedStylesPanel]) {
      [NSException raise:NSInternalInconsistencyException
                  format:@"StylesPanel.gorm could not be loaded"];
    }
    LocalizeWindow(((StylesPanel *)sharedStylesPanel)->panel);
    [sharedStylesPanel _arrangePanel];
  }
  return sharedStylesPanel;
}

/* The interface file puts Add, Remove and Set above the list and Clear
 * and Apply below it, each stretched to its own width. The list goes on
 * top and the buttons in two rows under it: those that edit the list of
 * styles on the left, those that act on the text on the right. */
- (void) _arrangePanel
{
  NSView *content = [panel contentView];
  NSArray *views = [content subviews];
  NSScrollView *scroll = [stylesList enclosingScrollView];
  NSButton *add = ButtonWithAction(views, @selector(addStyle:), -1);
  NSButton *remove = ButtonWithAction(views, @selector(removeStyle:), -1);
  NSButton *set = ButtonWithAction(views, @selector(performStylesPanelAction:), SetStyleTag);
  NSButton *clear = ButtonWithAction(views, @selector(performStylesPanelAction:), ClearStyleTag);
  NSButton *apply = nil;
  NSArray *buttons;
  NSArray *rows;
  CGFloat buttonWidth = 0;
  CGFloat buttonHeight = NSHeight([add frame]);
  CGFloat width = NSWidth([content frame]);
  CGFloat height = NSHeight([content frame]);
  CGFloat y = PanelMargin;

  for (NSView *view in views) {
    if ([view isKindOfClass:[NSButton class]]
        && sel_isEqual([(NSButton *)view action], @selector(performStylesPanelAction:))
        && view != set && view != clear) {
      apply = (NSButton *)view;
    }
  }
  if (apply == nil) {
    [NSException raise:NSInternalInconsistencyException
                format:@"StylesPanel.gorm no longer has the Apply button"];
  }
  buttons = [NSArray arrayWithObjects:add, remove, set, clear, apply, nil];
  for (NSButton *button in buttons) {
    [button sizeToFit];
    buttonWidth = MAX(buttonWidth, NSWidth([button frame]) + 2 * PanelMargin);
  }
  width = MAX(width, 3 * buttonWidth + 2 * ButtonGap + 3 * PanelMargin);
  /* Resized before the layout, which the autoresizing would shift. */
  [panel setContentSize:NSMakeSize(width, height)];

  /* Bottom row first, as the content view counts from the bottom. */
  rows = [NSArray arrayWithObjects:
    [NSArray arrayWithObjects:clear, [NSNull null], apply, nil],
    [NSArray arrayWithObjects:add, remove, set, nil], nil];
  for (NSArray *row in rows) {
    CGFloat x = PanelMargin;

    for (id button in row) {
      if (button == [NSNull null]) {
        x += buttonWidth + ButtonGap;
        continue;
      }
      if (button == [row lastObject]) {
        x = width - PanelMargin - buttonWidth;
        [button setAutoresizingMask:NSViewMinXMargin | NSViewMaxYMargin];
      }
      else {
        [button setAutoresizingMask:NSViewMaxXMargin | NSViewMaxYMargin];
      }
      [button setFrame:NSMakeRect(x, y, buttonWidth, buttonHeight)];
      x += buttonWidth + ButtonGap;
    }
    y += buttonHeight + ButtonGap;
  }
  y += PanelMargin - ButtonGap;
  [scroll setFrame:NSMakeRect(PanelMargin, y, width - 2 * PanelMargin,
                              height - y - PanelMargin)];
  [scroll setAutoresizingMask:NSViewWidthSizable | NSViewHeightSizable];
  [panel setContentMinSize:NSMakeSize(width, y + 4 * [stylesList rowHeight] + PanelMargin)];

  selectionButtons = [[NSArray alloc] initWithObjects:remove, set, apply, nil];
  [self _updateButtons];
}

- (void) _updateButtons
{
  BOOL selected = [stylesList selectedRow] >= 0;

  for (NSButton *button in selectionButtons) {
    [button setEnabled:selected];
  }
}

- (void) tableViewSelectionDidChange:(NSNotification *)note
{
  [self _updateButtons];
}

- (void) dealloc {
  [styles release];
  [stylesMenu release];
  [selectionButtons release];
  [super dealloc];
}

- (void) setStylesMenu:(NSMenu*) menu {
  [stylesMenu autorelease];
  stylesMenu = [menu retain];
  [self updateStylesMenu];
}

- (void) orderFrontStylesPanel:(id)sender {
  [panel makeKeyAndOrderFront:nil];
  [stylesList reloadData];
}

- (void) updateStylesMenu
{
  NSMutableArray* toremove = [NSMutableArray array];
  for (NSMenuItem* it in [stylesMenu itemArray]) {
    if ([it tag] == STYLE_ITEM_TAG) {
      [toremove addObject:it];
    }
  }
  for (NSMenuItem* it in toremove) {
    [stylesMenu removeItem:it];
  }

  /* Styles named with a leading underscore stay out of the menu; the
   * others get Command-1 to Command-9 in order. */
  NSInteger key = 1;
  NSUInteger idx;
  NSMenuItem *separator = (NSMenuItem *)[NSMenuItem separatorItem];

  [separator setTag:STYLE_ITEM_TAG];
  [stylesMenu addItem:separator];
  for (idx = 0; idx < [styles count]; idx++) {
    NSString *title = [[styles objectAtIndex:idx] valueForKey:@"title"];
    if ([title hasPrefix:@"_"]) {
      continue;
    }

    NSString *keyEquivalent = @"";
    if (key <= 9) {
      keyEquivalent = [NSString stringWithFormat:@"%ld", (long)key];
    }
    NSMenuItem *item = (NSMenuItem *)[stylesMenu addItemWithTitle:title
                                             action:@selector(applyMenuItem:)
                                      keyEquivalent:keyEquivalent];
    [item setTarget:self];
    [item setRepresentedObject:[NSNumber numberWithUnsignedInteger:idx]];
    [item setTag:STYLE_ITEM_TAG];
    key++;
  }
}

- (void) applyMenuItem:(id)sender {
  NSInteger row = [[sender representedObject] integerValue];
  [stylesList selectRow:row byExtendingSelection:NO];

  [NSApp sendAction:@selector(performStylesPanelAction:) to:nil from:sender];
}

- (void) _saveAndReload {
  [stylesList reloadData];
  [self _updateButtons];

  [self save];
  [self updateStylesMenu];
}

- (void) load {
  NSUserDefaults* defs = [NSUserDefaults standardUserDefaults];
  NSArray* ls = [defs objectForKey:@"styles"];

  [styles removeAllObjects];

  if ([ls count] > 0) {
    for (NSDictionary* it in ls) {
      NSMutableDictionary* dict = [[it mutableCopy] autorelease];
      NSData* data = [dict valueForKey:@"attributes"];
      if (data) {
        [dict setValue:attributesForData(data) forKey:@"attributes"];
      }
      else {
        [dict setValue:[NSDictionary dictionary] forKey:@"attributes"];
      }

      [styles addObject:dict];
    }
  }
  else {
    NSMutableDictionary* it = [NSMutableDictionary dictionary];
    [it setValue:_(@"Body") forKey:@"title"];
    [styles addObject:it];
    
    it = [NSMutableDictionary dictionary];
    [it setValue:_(@"Header") forKey:@"title"];
    [styles addObject:it];
    
    it = [NSMutableDictionary dictionary];
    [it setValue:_(@"Footer") forKey:@"title"];
    [styles addObject:it];
  }
}

- (void) save {
  NSUserDefaults* defs = [NSUserDefaults standardUserDefaults];
  NSMutableArray* tosave = [NSMutableArray array];

  for (NSDictionary* it in styles) {
    NSMutableDictionary* dict = [[it mutableCopy] autorelease];
    if ([dict valueForKey:@"attributes"]) {
      NSData* data = dataForAttributes([dict valueForKey:@"attributes"]);
      [dict setValue:data forKey:@"attributes"];
    }
    [tosave addObject:dict];
  }

  [defs setObject:tosave forKey:@"styles"];
  [defs synchronize];
}

- (void) setSelectedStyle:(NSDictionary*) style {
  NSInteger row = [stylesList selectedRow];
  if (row < 0) {
    return;
  }
  
  NSMutableDictionary* it = [styles objectAtIndex:row];
  [it setValue:style forKey:@"attributes"];

  [self _saveAndReload];
}

- (NSDictionary*) selectedStyle {
  NSInteger row = [stylesList selectedRow];
  if (row < 0) {
    return nil;
  }

  NSMutableDictionary* it = [styles objectAtIndex:row];
  return [it valueForKey:@"attributes"];
}

- (void) addStyle:(id) sender {
  NSMutableDictionary* it = [NSMutableDictionary dictionary];
  NSInteger row = [styles count];

  [it setValue:_(@"New Style") forKey:@"title"];
  [styles addObject:it];
  [self _saveAndReload];

  /* The new style is named next, so its name is ready to type over. */
  [stylesList selectRow:row byExtendingSelection:NO];
  [stylesList editColumn:0 row:row withEvent:nil select:YES];
}

- (void) removeStyle:(id) sender {
  NSInteger row = [stylesList selectedRow];
  if (row < 0) {
    return;
  }

  [styles removeObjectAtIndex:row];
  
  [self _saveAndReload];
}

- (id) tableView:(NSTableView*) table objectValueForTableColumn:(NSTableColumn*) col row:(NSInteger) row {
  NSDictionary* it = [styles objectAtIndex: row];
  
  NSString* title = [it valueForKey:@"title"];
  NSMutableDictionary* attr = [[[it valueForKey:@"attributes"] mutableCopy] autorelease];
  NSMutableAttributedString* str = [[[NSMutableAttributedString alloc] initWithString: title] autorelease];
  if (attr) {
    NSFont* font = [attr valueForKey:@"NSFont"];
    /* Big styles show smaller, so the rows keep one height. */
    if (font) {
      if ([font pointSize] > 20) {
        font = [[NSFontManager sharedFontManager] convertFont:font toSize:20];
        [attr setValue:font forKey:@"NSFont"];
      }
    }
    [str setAttributes:attr range:NSMakeRange(0, [str length])];
  }
  return str;
}

- (void) tableView:(NSTableView*)table setObjectValue:(id)obj forTableColumn:(NSTableColumn*)col row:(NSInteger)row {
  if ([obj length] > 0) {
    NSMutableDictionary* it = [styles objectAtIndex: row];
    [it setValue:obj forKey:@"title"];
    /* Reloading while the table still edits the row ends the edit badly,
     * so it waits for the edit to finish. */
    [self performSelector:@selector(_saveAndReload) withObject:nil afterDelay:0.1];
  }
}

- (NSInteger) numberOfRowsInTableView:(NSTableView*) table {
  return [styles count];
}

@end
