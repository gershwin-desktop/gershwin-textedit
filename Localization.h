#import <AppKit/AppKit.h>

/*
  The interface files exist in English only. The text they show is
  translated as they load, from the same Localizable.strings that holds
  the text TextEdit sets in code, so a language is one strings file.
*/

/* Translates the titles of the menu, its items and their submenus. */
extern void LocalizeMenu(NSMenu *menu);

/* Translates the title of the window and the text of its controls. */
extern void LocalizeWindow(NSWindow *window);

/* Translates the text of the view and the controls inside it. */
extern void LocalizeView(NSView *view);

/* Translations are often longer than the English the interface files are
 * sized for. Lays out the views, which share a superview, for their text:
 * each column is as wide as its widest control and keeps its gap to the
 * column on its left, so labels of one column stay aligned. Pop-up
 * buttons, editable fields and the views in keep hold the user's text and
 * keep their width. Returns how much wider the superview has to be. */
extern CGFloat FitContentsToText(NSArray *views, NSArray *keep);

/* Fits the controls of the window to their text as FitContentsToText
 * does and widens the window to match; it cannot be made narrower again.
 * Views that span most of the window, such as a list across it, take no
 * part in the columns and widen with the window. */
extern void FitWindowToText(NSWindow *window);
