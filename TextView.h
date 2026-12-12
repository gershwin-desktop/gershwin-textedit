#import <Foundation/Foundation.h>
#import <AppKit/AppKit.h>
#import "StylesPanel.h"

@interface TextView : NSTextView {
  IBOutlet NSPanel* linkPanel;
  IBOutlet NSTextField* linkField;
  /* What Undo calls the change the current action makes */
  NSString *undoActionName;
}
- (void) orderFrontLinkPanel:(id)sender;
- (void) peformLinkPanelAction:(id)sender;

- (void) orderFrontStylesPanel:(id)sender;
- (void) performStylesPanelAction:(id)sender;
@end
