#import <AppKit/NSView.h>
@class NSPrintInfo;
@class NSColor;

/* The print info key for the title of a printout; a printout whose info
 * has it gets a header with that title and the date, and a footer with
 * the page number. */
extern NSString *PrintHeaderTitleKey;

void DrawPrintHeaderAndFooter(NSSize pageSize);

@interface MultiplePageView : NSView {
    NSPrintInfo *printInfo;
    NSColor *lineColor;
    NSColor *marginColor;
    unsigned numPages;
}

- (void)setPrintInfo:(NSPrintInfo *)anObject;
- (NSPrintInfo *)printInfo;
- (float)pageSeparatorHeight;
- (NSSize)documentSizeInPage;	/* Returns the area where the document can draw */
- (NSRect)documentRectForPageNumber:(unsigned)pageNumber;	/* First page is page 0 */
- (NSRect)pageRectForPageNumber:(unsigned)pageNumber;	/* First page is page 0 */
- (void)setNumberOfPages:(unsigned)num;
- (unsigned)numberOfPages;
- (void)setLineColor:(NSColor *)color;
- (NSColor *)lineColor;
- (void)setMarginColor:(NSColor *)color;
- (NSColor *)marginColor;

@end
