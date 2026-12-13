/*
        MultiplePageView.m
	Copyright (c) 1995-1996, NeXT Software, Inc.
        All rights reserved.
        Author: Ali Ozer

	You may freely copy, distribute and reuse the code in this example.
	NeXT disclaims any warranty of any kind, expressed or implied,
	as to its fitness for any particular use.

        View which holds all the pages together in the multiple-page case
*/

#import <AppKit/AppKit.h>
#import "MultiplePageView.h"
#import "Localization.h"

NSString *PrintHeaderTitleKey = @"io.github.gershwin-desktop.TextEdit.PrintHeaderTitle";

/* libs-gui calls drawPageBorderWithSize: with the origin at the corner of
 * the printable area and the size of that area, so the header and footer
 * sit centered in the top and bottom margins. */
void DrawPrintHeaderAndFooter(NSSize pageSize)
{
  NSPrintOperation *op = [NSPrintOperation currentOperation];
  NSPrintInfo *info = [op printInfo];
  NSString *title = [[info dictionary] objectForKey:PrintHeaderTitleKey];
  NSDictionary *attributes;
  NSDateFormatter *formatter;
  NSString *date;
  NSString *page;
  NSNumber *total;
  NSInteger last;
  NSSize size;
  CGFloat top;
  CGFloat bottom;

  if (title == nil) {
    return;
  }
  attributes = [NSDictionary dictionaryWithObject:[NSFont systemFontOfSize:9.0]
                                           forKey:NSFontAttributeName];
  formatter = [[[NSDateFormatter alloc] init] autorelease];
  [formatter setDateStyle:NSDateFormatterMediumStyle];
  [formatter setTimeStyle:NSDateFormatterShortStyle];
  date = [formatter stringFromDate:[NSDate date]];
  total = [[info dictionary] objectForKey:@"NSPrintTotalPages"];
  if (total == nil) {
    [NSException raise:NSInternalInconsistencyException
                format:@"The print operation has no page count"];
  }
  /* libs-gui stores one past the last page number as the total. */
  last = [total integerValue] - 1;
  page = [NSString stringWithFormat:_(@"Page %ld of %ld"),
    (long)[op currentPage], (long)last];
  size = [title sizeWithAttributes:attributes];
  top = pageSize.height + ([info topMargin] - size.height) / 2.0;
  bottom = -([info bottomMargin] + size.height) / 2.0;

  [title drawAtPoint:NSMakePoint(0.0, top) withAttributes:attributes];
  size = [date sizeWithAttributes:attributes];
  [date drawAtPoint:NSMakePoint(pageSize.width - size.width, top)
     withAttributes:attributes];
  size = [page sizeWithAttributes:attributes];
  [page drawAtPoint:NSMakePoint((pageSize.width - size.width) / 2.0, bottom)
     withAttributes:attributes];
}

@implementation MultiplePageView

- (id)initWithFrame:(NSRect)rect {
    if ((self = [super initWithFrame:rect])) {
        numPages = 0;
        [self setLineColor:[NSColor lightGrayColor]];
        [self setMarginColor:[NSColor whiteColor]];
	/* This will set the frame to be whatever's appropriate... */
        [self setPrintInfo:[NSPrintInfo sharedPrintInfo]];
    }
    return self;
}

- (BOOL)isFlipped {
    return YES;
}

- (BOOL)isOpaque {
    return YES;
}

- (void)updateFrame {
    if ([self superview]) {
        NSRect rect = NSZeroRect;
        rect.size = [printInfo paperSize];
        rect.size.height = rect.size.height * numPages;
        if (numPages > 1) rect.size.height += [self pageSeparatorHeight] * (numPages - 1);
        rect.size = [self convertSize:rect.size toView:[self superview]];
        [self setFrame:rect];
    }
}

- (void)setPrintInfo:(NSPrintInfo *)anObject {
    if (printInfo != anObject) {
        [printInfo autorelease];
        printInfo = [anObject copy];
        [self updateFrame];
        [self setNeedsDisplay:YES];	/* Because the page size might change (could optimize this) */
    }
}

- (NSPrintInfo *)printInfo {
    return printInfo;
}

- (void)setNumberOfPages:(unsigned)num {
    if (numPages != num) {
	NSRect oldFrame = [self frame];
        NSRect newFrame;
        numPages = num;
        [self updateFrame];
	newFrame = [self frame];
        if (newFrame.size.height > oldFrame.size.height) {
	    [self setNeedsDisplayInRect:NSMakeRect(oldFrame.origin.x, NSMaxY(oldFrame), oldFrame.size.width, NSMaxY(newFrame) - NSMaxY(oldFrame))];
        }
    }
}

- (unsigned)numberOfPages {
    return numPages;
}
    
- (float)pageSeparatorHeight {
    return 5.0;
}

- (void)dealloc {
    [printInfo release];
    [super dealloc];
}

- (NSSize)documentSizeInPage {
    NSSize paperSize = [printInfo paperSize];
    paperSize.width -= ([printInfo leftMargin] + [printInfo rightMargin]);
    paperSize.height -= ([printInfo topMargin] + [printInfo bottomMargin]);
    return paperSize;
}

- (NSRect)documentRectForPageNumber:(unsigned)pageNumber {	/* First page is page 0, of course! */
    NSRect rect = [self pageRectForPageNumber:pageNumber];
    rect.origin.x += [printInfo leftMargin];
    rect.origin.y += [printInfo topMargin];
    rect.size = [self documentSizeInPage];
    return rect;
}

- (NSRect)pageRectForPageNumber:(unsigned)pageNumber {
    NSRect rect;
    rect.size = [printInfo paperSize];
    rect.origin = [self frame].origin;
    rect.origin.y += ((rect.size.height + [self pageSeparatorHeight]) * pageNumber);
    return rect;
}

- (void)setLineColor:(NSColor *)color {
    if (color != lineColor) {
        [lineColor autorelease];
        lineColor = [color copy];
        [self setNeedsDisplay:YES];
    }
}

- (NSColor *)lineColor {
    return lineColor;
}

- (void)setMarginColor:(NSColor *)color {
    if (color != marginColor) {
        [marginColor autorelease];
        marginColor = [color copy];
        [self setNeedsDisplay:YES];
    }
}

- (NSColor *)marginColor {
    return marginColor;
}

- (void)drawRect:(NSRect)rect {
    if ([[NSGraphicsContext currentContext] isDrawingToScreen]) {
        NSSize paperSize = [printInfo paperSize];
        unsigned firstPage = rect.origin.y / (paperSize.height + [self pageSeparatorHeight]);
        unsigned lastPage = NSMaxY(rect) / (paperSize.height + [self pageSeparatorHeight]);
        unsigned cnt;
        
        [marginColor set];
        NSRectFill(rect);

        [lineColor set];
        for (cnt = firstPage; cnt <= lastPage; cnt++) {
            NSRect docRect = NSInsetRect([self documentRectForPageNumber:cnt], -1.0, -1.0);
            NSFrameRectWithWidth(docRect, 0.0);
        }

        if ([[self superview] isKindOfClass:[NSClipView class]]) {
	    NSColor *backgroundColor = [(NSClipView *)[self superview] backgroundColor];
            [backgroundColor set];
            for (cnt = firstPage; cnt <= lastPage; cnt++) {
                NSRect pageRect = [self pageRectForPageNumber:cnt];
                NSRectFill (NSMakeRect(pageRect.origin.x, NSMaxY(pageRect), pageRect.size.width, [self pageSeparatorHeight]));
            }
        }
    }
}

/**** Printing support... ****/

- (BOOL)knowsPagesFirst:(int *)firstPageNum last:(int *)lastPageNum {
    *lastPageNum = [self numberOfPages];
    return YES;     
}

- (void)drawPageBorderWithSize:(NSSize)size {
    DrawPrintHeaderAndFooter(size);
}

- (NSRect)rectForPage:(NSInteger)page {
    return [self documentRectForPageNumber:page-1];  /* Our page numbers start from 0; the kit's from 1 */
}

@end

/*

 2/16/95 aozer	Created for Edit II.
 4/20/95 aozer	Implemented printing

*/
