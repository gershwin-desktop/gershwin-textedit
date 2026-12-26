#import <Foundation/Foundation.h>
#import <AppKit/AppKit.h>
#import "FileObserver.h"
#import "StylesPanel.h"
#import "TextFormat.h"

@class NSTextView;
@class NSTextStorage;
@class NSPrintInfo;

/*
  These get added to the string encodings so we have a common language to
  refer to file types
*/
enum {
  UnknownStringEncoding = -1000,
  RichTextStringEncoding = -1001,
  RichTextWithGraphicsStringEncoding = -1002
};

/* List of encodings to display in the open/save panels */
extern const int *SupportedEncodings (void);

/*
  Set up an encoding popup with the specified parameters. If the popup
  contains 1 item, it's also initialized with the supported encodings.
*/
/*
  The title of the numberth untitled document of the session: the first
  is plain "Untitled", later ones carry their number.
*/
extern NSString *UntitledDocumentTitle(NSUInteger number);

/* Errors of -loadFromPath:encoding:error: */
extern NSString * const DocumentErrorDomain;
enum {
  DocumentUnreadableError = 1,	/* not readable, or not text */
  DocumentWrongEncodingError = 2	/* not valid in the encoding */
};

/*
  fileName, or fileName with its extension replaced by one that fits the
  format encoding stands for: rtf, rtfd, or txt for plain text saved
  under a rich text extension. Any other extension fits plain text.
*/
extern NSString *FileNameForSavingInFormat(NSString *fileName, int encoding);

/*
  Fills popup with the encodings TextEdit supports and selects one. With
  automaticTitle, the first entry is that title and stands for no
  particular encoding; with nil there is no such entry.
*/
extern void SetUpEncodingPopupButton(NSPopUpButton *popup, int selectedEncoding,
                                     NSString *automaticTitle);

@interface Document : NSObject
{
  NSTextStorage *textStorage;
  int	           documentEncoding;
  NSString      *documentName;		 /* If nil, never saved */
  NSScrollView  *scrollView;		 /* ScrollView containing document */
  NSPrintInfo   *printInfo;		 /* PrintInfo, used when hasMultiplePages is true */
  NSString      *potentialSaveDirectory; /* if non-nil, is path prefix where to save it. */
  NSRect        unzoomedFrame;  /* the frame Zoom returns to; empty when not zoomed */

  FileObserver  *fileObserver;
  
  BOOL	isDocumentEdited;
  BOOL	hasMultiplePages;
  BOOL	isRichText;
  BOOL  isSelecting;
  BOOL  isReadOnly;
  NSMutableDictionary *documentInfo;	/* author, title and the like */
  int	encodingIfPlainText;
  TextLineEnding lineEnding;	 /* of the plain text file */
  NSUInteger untitledNumber;	 /* 0 until the document is first untitled */
  NSUndoManager *undoManager;
}

// Don't call -init; call one of these methods... */

/*
  Should be an absolute path here; nil for untitled.
*/
- (id) initWithPath: (NSString *)filename
           encoding: (int)encoding
              error: (NSError **)error;
/*
  Brings window front. Checks to see if document already open.
*/
+ (BOOL) openDocumentWithPath: (NSString *)filename
                     encoding: (int)encoding
                        error: (NSError **)error;
/*
  Shows why a file could not be opened. With more files to open, the
  alert offers to stop; returns NO when the user stops.
*/
+ (BOOL) presentOpenError: (NSError *)error moreToOpen: (BOOL)moreToOpen;
+ (BOOL) openUntitled;	/* Brings window front */

/*
  These set/get the documentName instance var and also set the window title
  accordingly. "nil" is used if no title.
*/
- (void) setDocumentName: (NSString *)fileName;
- (NSString *) documentName;

/*
  Adds the document's file to Open Recent; the document must have a name.
*/
- (void) noteRecentDocument;

/*
  These determine if document has been edited since last save
*/
- (void) setDocumentEdited: (BOOL)flag;
- (BOOL) isDocumentEdited;

/*
  Is the document rich?
*/
- (BOOL) isRichText;
- (void) setRichText: (BOOL)flag;
/* The font and paragraph style text starts with in a rich or plain text
 * document. */
- (NSDictionary *) _textAttributesForRichText: (BOOL)flag;
/* Sets up the view for rich or plain text without touching the text. */
- (void) _setUpForRichText: (BOOL)flag;

/*
  A read-only document can be selected, copied and printed but not
  changed; rich text keeps the setting in its file.
*/
- (BOOL) isReadOnly;
- (void) setReadOnly: (BOOL)flag;
- (void) toggleReadOnly: (id)sender;

/*
  The author, title, keywords and the like, keyed by the document
  attributes in DocumentInfoKeys(); rich text keeps them in its file.
  Setting a value marks the document edited; nil removes it.
*/
extern NSArray *DocumentInfoKeys(void);
- (NSDictionary *) documentInfo;
- (void) setDocumentInfoValue: (id)value forKey: (NSString *)key;

/*
  Hyphenation factor (0.0-1.0, 0.0 == disabled)
*/
- (float) hyphenationFactor;
- (void) setHyphenationFactor: (float)factor;

/*
  View size (as it should be saved in a RTF file)
*/
- (NSSize) viewSize;
- (void) setViewSize: (NSSize)size;

/* Attributes */
- (NSTextStorage *) textStorage;
- (NSTextView *) firstTextView;
- (NSWindow *) window;
- (NSLayoutManager *) layoutManager;
- (NSUndoManager *) undoManager;

/* Misc methods */
+ (Document *) documentForWindow: (NSWindow *)window;
+ (Document *) documentForPath: (NSString *)filename;
+ (NSString *) cleanedUpPath: (NSString *)filename;
+ (NSView *) encodingAccessory: (int)defaultEncoding
                automaticTitle: (NSString *)automaticTitle;
+ (unsigned int) numberOfOpenDocuments;
- (void) doForegroundLayoutToCharacterIndex: (unsigned)loc;

/* Page-oriented methods */
- (void) addPage;
- (void) removePage;
- (unsigned int) numberOfPages;
- (void) setHasMultiplePages:(BOOL)flag;
- (BOOL) hasMultiplePages;
- (void) setPrintInfo:(NSPrintInfo *)anObject;
- (NSPrintInfo *) printInfo;

/* Printing a document */
- (void) printDocumentUsingPrintPanel: (BOOL)uiFlag;

// Saving helpers. These return NO or nil if user cancels the save...
- (BOOL) getDocumentName: (NSString **)newName
                encoding: (int *)encodingForSaving
                 oldName: (NSString *)oldName
             oldEncoding: (int)encoding;
/*
  Saves under documentName; if not set, tries to set it first
*/
- (BOOL) saveDocument: (BOOL)showSavePanel;
/*
  The name the document is shown under: its file name, or its Untitled
  title.
*/
- (NSString *) displayName;

/*
  Makes sure the document is saved or the user does not care about its
  changes, asking in a sheet if it is edited, then sends the delegate
  - (void)document:(Document *)document shouldClose:(BOOL)shouldClose
         contextInfo:(void *)contextInfo
  with NO if the user cancelled. The document is not closed.
*/
- (void) canCloseDocumentWithDelegate: (id)delegate
                  shouldCloseSelector: (SEL)shouldCloseSelector
                          contextInfo: (void *)contextInfo;
+ (void) openWithEncodingAccessory: (BOOL)flag;

/* Outlet methods */
+ (void) setEncodingPopupButton: (id)anObject;	/* In the save panel... */
+ (void) setEncodingAccessory: (id)anObject;	/* In the save panel... */

/* Action methods */
+ (void) open: (id)sender;
- (void) undo: (id)sender;
- (void) redo: (id)sender;
- (void) saveAs: (id)sender;
- (void) save: (id)sender;
- (void) revert: (id)sender;
- (void) close: (id)sender;
- (void) runPageLayout: (id)sender;
- (void) toggleRich: (id)sender;
- (void) togglePageBreaks: (id)sender;
- (void) chooseAndAttachFiles:(id)sender;
/*
  action cover for [self printDocumentUsingPrintPanel:YES]
*/
- (void) printDocument: (id)sender;

/*
  When the preference "OpenPanelFollowsMainWindow" is set to YES, this is
  used to save/get the last used directory for the save/open panel.
*/
+ (void) setLastOpenSavePanelDirectory: (NSString *)dir;
+ (NSString *) openSavePanelDirectory;

/*
  setPotentialSaveDirectory gets called automatically when a doc is made
  "new" UNTITLED.  The name is taken from the current main window, if any.
  The directory is used to put up the save panel the first time the doc is
  saved from the UNTITLED state.  It is only used when the preference
  "OpenPanelFollowsMainWindow" is set to YES.
*/
- (void) setPotentialSaveDirectory: (NSString *)nm;
- (NSString *) potentialSaveDirectory;


/* Delegation messages */
- (void) textView: (NSTextView *)view doubleClickedOnCell: (id <NSTextAttachmentCell>)cell
           inRect: (NSRect)rect;

- (void) textView: (NSTextView *)view draggedCell: (id <NSTextAttachmentCell>)cell
           inRect: (NSRect)rect
            event: (NSEvent *)event;
- (void) textDidChange: (NSNotification *)textObject;
- (void) layoutManager: (NSLayoutManager *)layoutManager didCompleteLayoutForTextContainer: (NSTextContainer *)textContainer atEnd: (BOOL)layoutFinishedFlag;
- (BOOL) windowShouldClose: (id)sender;
- (void) windowWillClose: (NSNotification *)notification;

@end

@interface Document (ReadWrite)

/*
  File loading. Returns NO and sets error, which says why, if not
  successful. Doesn't set documentName. If encoding is Unknown, it is
  detected from a byte order mark, else the Preferences encoding is used.
*/
- (BOOL) loadFromPath:(NSString *)fileName
             encoding:(int)encoding
                error:(NSError **)error;
- (BOOL) saveToPath:(NSString *)fileName encoding:(int)encoding updateFilenames:(BOOL)updateFileNamesFlag;

@end
