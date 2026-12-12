#import "ObjectTesting.h"
#import "Document.h"

int main()
{
  NSAutoreleasePool *pool = [NSAutoreleasePool new];

  PASS_EQUAL(FileNameForSavingInFormat(@"/a/Notes.rtf", RichTextStringEncoding),
             @"/a/Notes.rtf", "an RTF name fits RTF");
  PASS_EQUAL(FileNameForSavingInFormat(@"/a/Notes.RTF", RichTextStringEncoding),
             @"/a/Notes.RTF", "extensions compare without case");
  PASS_EQUAL(FileNameForSavingInFormat(@"/a/Notes.txt", RichTextStringEncoding),
             @"/a/Notes.rtf", "a plain text name made rich becomes RTF");
  PASS_EQUAL(FileNameForSavingInFormat(@"/a/Notes.rtf", RichTextWithGraphicsStringEncoding),
             @"/a/Notes.rtfd", "an RTF name with attachments becomes RTFD");
  PASS_EQUAL(FileNameForSavingInFormat(@"/a/Notes.rtf", NSUTF8StringEncoding),
             @"/a/Notes.txt", "an RTF name made plain becomes txt");
  PASS_EQUAL(FileNameForSavingInFormat(@"/a/Makefile", NSUTF8StringEncoding),
             @"/a/Makefile", "plain text keeps a name without extension");
  PASS_EQUAL(FileNameForSavingInFormat(@"/a/main.c", NSUTF8StringEncoding),
             @"/a/main.c", "plain text keeps any other extension");
  PASS_EQUAL(FileNameForSavingInFormat(@"/a/Notes", RichTextStringEncoding),
             @"/a/Notes.rtf", "rich text without extension gets one");

  [pool release];
  return 0;
}
