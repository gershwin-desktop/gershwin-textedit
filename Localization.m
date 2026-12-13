#import "Localization.h"

static NSString *Localized(NSString *text)
{
  if ([text length] == 0) {
    return text;
  }
  return [[NSBundle mainBundle] localizedStringForKey:text value:text table:nil];
}

void LocalizeMenu(NSMenu *menu)
{
  [menu setTitle:Localized([menu title])];
  for (NSMenuItem *item in [menu itemArray]) {
    if ([item isSeparatorItem]) {
      continue;
    }
    [item setTitle:Localized([item title])];
    if ([item submenu] != nil) {
      LocalizeMenu([item submenu]);
    }
  }
}

static void LocalizeCell(NSCell *cell)
{
  if ([cell isKindOfClass:[NSButtonCell class]]) {
    [(NSButtonCell *)cell setTitle:Localized([cell title])];
    [(NSButtonCell *)cell setAlternateTitle:Localized([(NSButtonCell *)cell alternateTitle])];
  }
}

void LocalizeView(NSView *view)
{
  if ([view isKindOfClass:[NSBox class]]) {
    [(NSBox *)view setTitle:Localized([(NSBox *)view title])];
  } else if ([view isKindOfClass:[NSMatrix class]]) {
    for (NSCell *cell in [(NSMatrix *)view cells]) {
      LocalizeCell(cell);
    }
  } else if ([view isKindOfClass:[NSPopUpButton class]]) {
    for (NSMenuItem *item in [(NSPopUpButton *)view itemArray]) {
      [item setTitle:Localized([item title])];
    }
  } else if ([view isKindOfClass:[NSButton class]]) {
    LocalizeCell([(NSButton *)view cell]);
  } else if ([view isKindOfClass:[NSTextField class]]
             && ![(NSTextField *)view isEditable]) {
    /* Labels only: an editable field holds the user's text. */
    [(NSTextField *)view setStringValue:Localized([(NSTextField *)view stringValue])];
  } else if ([view isKindOfClass:[NSTableView class]]) {
    for (NSTableColumn *column in [(NSTableView *)view tableColumns]) {
      [[column headerCell] setStringValue:Localized([[column headerCell] stringValue])];
    }
  }
  for (NSView *subview in [view subviews]) {
    LocalizeView(subview);
  }
}

void LocalizeWindow(NSWindow *window)
{
  [window setTitle:Localized([window title])];
  LocalizeView([window contentView]);
}

static BOOL StretchesWithWindow(NSView *view)
{
  return ([view autoresizingMask] & NSViewWidthSizable) != 0;
}

/* The width a control needs for its translated text. Controls never get
 * narrower than the interface file makes them, so shorter translations
 * leave the layout alone, except those that stretch with the window: they
 * take up the room that is left afterwards. Pop-up buttons, editable fields and the views
 * in keep hold the user's text, not the panel's, so they keep their
 * width. */
static CGFloat FittingWidth(NSView *view, NSArray *keep)
{
  CGFloat width = NSWidth([view frame]);

  if ([keep containsObject:view]
      || [view isKindOfClass:[NSPopUpButton class]]
      || ([view isKindOfClass:[NSTextField class]] && [(NSTextField *)view isEditable])) {
    return width;
  }
  if ([view isKindOfClass:[NSMatrix class]]) {
    for (NSCell *cell in [(NSMatrix *)view cells]) {
      width = MAX(width, [cell cellSize].width);
    }
  } else if ([view isKindOfClass:[NSControl class]]) {
    CGFloat needed = [[(NSControl *)view cell] cellSize].width;

    width = StretchesWithWindow(view) ? needed : MAX(width, needed);
  }
  return width;
}

/* Views of one column start within this distance of each other. */
#define ColumnTolerance 4.0

CGFloat FitContentsToText(NSArray *subviews, NSArray *keep)
{
  NSArray *views = [subviews sortedArrayUsingComparator:
    ^NSComparisonResult(NSView *a, NSView *b) {
      CGFloat ax = NSMinX([a frame]);
      CGFloat bx = NSMinX([b frame]);

      if (ax < bx) {
        return NSOrderedAscending;
      }
      if (ax > bx) {
        return NSOrderedDescending;
      }
      return NSOrderedSame;
    }];
  NSMutableArray *columns = [NSMutableArray array];
  CGFloat originalRight = 0;
  CGFloat newRight = 0;
  CGFloat previousOriginalRight = 0;
  CGFloat previousNewRight = 0;

  for (NSView *view in views) {
    NSMutableArray *column = [columns lastObject];

    if (column == nil
        || NSMinX([view frame]) - NSMinX([[column objectAtIndex:0] frame]) > ColumnTolerance) {
      column = [NSMutableArray array];
      [columns addObject:column];
    }
    [column addObject:view];
    originalRight = MAX(originalRight, NSMaxX([view frame]));
  }

  for (NSArray *column in columns) {
    CGFloat originalLeft = NSMinX([[column objectAtIndex:0] frame]);
    CGFloat columnOriginalRight = 0;
    CGFloat width = 0;
    CGFloat left;

    for (NSView *view in column) {
      columnOriginalRight = MAX(columnOriginalRight, NSMaxX([view frame]));
      width = MAX(width, FittingWidth(view, keep) + NSMinX([view frame]) - originalLeft);
    }
    left = (previousOriginalRight == 0) ? originalLeft
      : previousNewRight + (originalLeft - previousOriginalRight);
    for (NSView *view in column) {
      NSRect frame = [view frame];
      CGFloat indent = NSMinX(frame) - originalLeft;

      frame.origin.x = left + indent;
      frame.size.width = width - indent;
      if ([view isKindOfClass:[NSMatrix class]]) {
        [(NSMatrix *)view setCellSize:NSMakeSize(NSWidth(frame),
                                                 [(NSMatrix *)view cellSize].height)];
      }
      [view setFrame:frame];
    }
    previousOriginalRight = columnOriginalRight;
    previousNewRight = left + width;
    newRight = MAX(newRight, previousNewRight);
  }

  /* Room left over goes to the last column that stretches with the
   * window, as it would if the window were resized. */
  for (NSInteger idx = [columns count] - 1; idx >= 0 && newRight < originalRight; idx--) {
    NSArray *column = [columns objectAtIndex:idx];
    CGFloat slack = originalRight - newRight;
    BOOL stretches = NO;

    for (NSView *view in column) {
      if (StretchesWithWindow(view) && ![keep containsObject:view]) {
        NSRect frame = [view frame];

        frame.size.width += slack;
        [view setFrame:frame];
        stretches = YES;
      }
    }
    if (stretches) {
      for (NSUInteger later = idx + 1; later < [columns count]; later++) {
        for (NSView *view in [columns objectAtIndex:later]) {
          [view setFrameOrigin:NSMakePoint(NSMinX([view frame]) + slack,
                                           NSMinY([view frame]))];
        }
      }
      newRight = originalRight;
    }
  }
  return MAX(0, newRight - originalRight);
}

void FitWindowToText(NSWindow *window)
{
  NSView *content = [window contentView];
  NSSize size = [content frame].size;
  NSSize minSize = [window contentMinSize];
  NSMutableArray *spanning = [NSMutableArray array];
  NSMutableArray *others = [NSMutableArray array];
  CGFloat growth;
  BOOL autoresizes = [content autoresizesSubviews];
  CGFloat left = size.width;
  CGFloat right = 0;

  for (NSView *view in [content subviews]) {
    left = MIN(left, NSMinX([view frame]));
    right = MAX(right, NSMaxX([view frame]));
  }
  for (NSView *view in [content subviews]) {
    if (NSMinX([view frame]) - left <= ColumnTolerance
        && right - NSMaxX([view frame]) <= ColumnTolerance) {
      [spanning addObject:view];
    } else {
      [others addObject:view];
    }
  }
  growth = FitContentsToText(others, nil);
  [content setNeedsDisplay:YES];
  if (growth == 0) {
    return;
  }
  /* The controls are already where they belong; the interface file's
   * resizing rules would move them again. */
  [content setAutoresizesSubviews:NO];
  [window setContentSize:NSMakeSize(size.width + growth, size.height)];
  [content setAutoresizesSubviews:autoresizes];
  [window setContentMinSize:NSMakeSize(MAX(minSize.width, size.width + growth),
                                       minSize.height)];
  for (NSView *view in spanning) {
    NSRect frame = [view frame];

    frame.size.width += growth;
    [view setFrame:frame];
  }
}
