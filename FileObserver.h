#import <Foundation/Foundation.h>
#import <AppKit/AppKit.h>

/* Polls files for modification while the application is inactive and
 * tells its delegate about each change. The delegate is not retained: it
 * owns the observer and must call -invalidate before it goes away, because
 * the pending poll keeps the observer itself alive. */
@interface FileObserver : NSObject 
{
  NSMutableDictionary *files;
  id delegate;
}
- (id) initWithDelegate:(id) del;
- (void) observeFile:(NSString*) file;
- (void) invalidate;
@end
