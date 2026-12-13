#import <AppKit/AppKit.h>

/*
  The Properties panel shows the author, title, keywords and the like of
  the document in the main window and changes them there. Only rich text
  files hold them, so the fields are off for plain text, for a document
  whose editing is prevented and when no document is open.
*/
@interface PropertiesPanel : NSObject <NSTextFieldDelegate>
{
  NSPanel *panel;
  NSArray *keys;	/* document attribute of each field, in field order */
  NSArray *fields;
  NSArray *labels;	/* grayed with their fields, which look alike either way */
  id shownDocument;	/* not retained: compared against, never messaged */
  BOOL shownEditable;
  NSDictionary *shownInfo;
}

+ (PropertiesPanel *) sharedInstance;
- (void) showProperties: (id)sender;

@end

/* The text a field shows for a document attribute: keywords are a list,
   shown separated by commas. */
extern NSString *PropertyFieldText(id value);
/* The attribute value for the text of a field, nil when it is empty. */
extern id PropertyValueForFieldText(NSString *key, NSString *text);
