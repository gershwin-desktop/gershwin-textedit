#import "ObjectTesting.h"
#import "Document.h"

int main()
{
  NSAutoreleasePool *pool = [NSAutoreleasePool new];

  PASS_EQUAL(UntitledDocumentTitle(1), @"Untitled",
             "the first untitled document has no number");
  PASS_EQUAL(UntitledDocumentTitle(2), @"Untitled 2",
             "later untitled documents are numbered");
  PASS_EQUAL(UntitledDocumentTitle(12), @"Untitled 12",
             "numbers are not padded");

  [pool release];
  return 0;
}
