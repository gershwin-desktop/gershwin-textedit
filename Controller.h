#import <Foundation/Foundation.h>

@class NSMenu;

@interface Controller: NSObject
{
  id infoPanel;
  id stylesMenu;
}

/* NSApplication delegate methods */
- (BOOL) application:(NSApplication *)app openFile:(NSString *)filename;
- (BOOL) application:(NSApplication *)app openTempFile: (NSString *)filename;
- (BOOL) applicationOpenUntitledFile: (NSApplication *)app;

/* Action methods */
- (void) createNew:(id)sender;
- (void) open:(id)sender;
- (void) saveAll:(id)sender;
- (void) undo:(id)sender;
- (void) redo:(id)sender;
- (void) showInfoPanel:(id)sender;

/*
  Points the items of the Edit > Find menu at the text view's find panel
  actions.
*/
+ (void) setUpFindMenu:(NSMenu *)findMenu;

/* Outlet methods */
- (void) setVersionField:(id)anObject;	// Fake; there's no outlet

@end
