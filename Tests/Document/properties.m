#import "ObjectTesting.h"
#import "PropertiesPanel.h"

int main()
{
  NSAutoreleasePool *pool = [NSAutoreleasePool new];
  NSArray *keywords = [NSArray arrayWithObjects:@"rtf", @"info", nil];

  PASS_EQUAL(PropertyFieldText(keywords), @"rtf, info",
             "keywords are shown separated by commas");
  PASS_EQUAL(PropertyFieldText(nil), @"", "a missing value shows nothing");
  PASS_EQUAL(PropertyFieldText(@"Jane"), @"Jane", "text is shown as it is");
  PASS_EQUAL(PropertyValueForFieldText(NSKeywordsDocumentAttribute, @" rtf ,, info,"),
             keywords, "keywords are split at commas, empty ones dropped");
  PASS(PropertyValueForFieldText(NSKeywordsDocumentAttribute, @" , ") == nil,
       "no keywords remove the attribute");
  PASS_EQUAL(PropertyValueForFieldText(NSAuthorDocumentAttribute, @"Jane Doe"),
             @"Jane Doe", "text is kept as typed");
  {
    NSMutableString *editorText = [NSMutableString stringWithString:@"Budget"];
    id value = PropertyValueForFieldText(NSSubjectDocumentAttribute, editorText);

    [editorText setString:@"other"];
    PASS_EQUAL(value, @"Budget", "the value does not change with the field editor");
  }
  PASS(PropertyValueForFieldText(NSTitleDocumentAttribute, @"  ") == nil,
       "an empty field removes the attribute");

  [pool release];
  return 0;
}
