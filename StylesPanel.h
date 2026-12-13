#import <AppKit/AppKit.h>

@interface StylesPanel : NSObject {
  IBOutlet NSPanel* panel;
  IBOutlet NSTableView* stylesList;

  NSMutableArray* styles;
  NSMenu* stylesMenu;
  /* Buttons that act on the selected style; the panel owns them. */
  NSArray* selectionButtons;
}

+ (id) sharedInstance;
- (void) orderFrontStylesPanel:(id)sender;
- (void) setStylesMenu:(NSMenu*) menu;
- (void) setSelectedStyle:(NSDictionary*) style;
- (NSDictionary*) selectedStyle;
@end
